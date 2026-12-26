#!/usr/bin/perl
use strict;
use warnings;

use Cwd qw(realpath);
use Encode qw(decode);
use Path::Tiny;
use Getopt::Long;
use URI;
use URI::Escape qw(uri_unescape);
use URI::file;

#load local dependencies
use lib path($0)->absolute->sibling("lib")->stringify;

use AbstractListing::HDD;
use AbstractListing::FTP;
use Database;

#retrieve options
#file filters options (warning, filters are cumulative)
my @filter_extensions;
my @filter_types;
#other options
my $is_uri = 0;

GetOptions(
	"extension=s" => \@filter_extensions,
	"type=s" => \@filter_types,
	"uri" => \$is_uri
) or exit 1;
@filter_extensions = map { lc decode_text($_) } @filter_extensions;

#retrieve parameter (which is untouched)
my $parameter = $ARGV[0];

if(!defined $parameter || !length $parameter) {
	print STDERR "Path or URI is required\n";
	exit 1;
}

#create URI object
my $uri;
if($is_uri) {
	$uri = URI->new($parameter);
}
else {
	#if parameter is a local path, transform it to an URI to normalize parameter management
	my $local_path = realpath($parameter);
	defined $local_path or die "$parameter is not a valid path : $!\n";
	$uri = URI::file->new($local_path, "unix");
}

#create good indexer according to URI
my $indexer;
my $scheme = $uri->scheme // "";
if($scheme eq "file") {
	$indexer = AbstractListing::HDD->new();
}
elsif($scheme eq "ftp") {
	$indexer = AbstractListing::FTP->new($uri->host, $uri->port, $uri->user, $uri->password);
}
else {
	print STDERR "Scheme \"$scheme\" is not supported\n";
	exit 1;
}

#indexation path (paths are percent-encoded in URIs)
my $path = uri_unescape($uri->path);
#remove trailing slashes to always identify a folder with the same path
$path =~ s{/+\z}{};
if(!length $path) {
	$path = "/";
}

#variable initialization
my $number_files = 0;
my $number_indexed_files = 0;
my $number_duplicates = 0;
my $number_unreadable_folders = 0;

my $host_id;

#database connection
my $db = Database->new()->connect();

#extension listing
print "Retrieving extensions...";
my $query = $db->prepare("SELECT extension, type FROM extensions");
$query->execute();
my %types;
while(my @type = $query->fetchrow_array()) {
	$types{$type[0]} = $type[1];
}
print "Ok\n";

my $query_charset = $db->prepare("SET NAMES 'utf8mb4'");
$query_charset->execute();

#find or register the host by hostname
my $hostname = lc $indexer->getHost();
($host_id) = $db->selectrow_array("SELECT id FROM hosts WHERE name = ?", undef, $hostname);
if(!defined $host_id) {
	$db->do("INSERT INTO hosts (name) VALUES (?) ON DUPLICATE KEY UPDATE id = LAST_INSERT_ID(id)", undef, $hostname);
	$host_id = $db->last_insert_id(undef, undef, 'hosts', 'id');
}

#query preparation
my $query_find_file = $db->prepare("SELECT id FROM files WHERE name = ? AND size = ?");
my $query_add_file = $db->prepare("INSERT INTO files (name, size, extension, type) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE id = LAST_INSERT_ID(id)");
my $query_add_location = $db->prepare("INSERT INTO hosts_files (id_host, id_file, path) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE id_file = VALUES(id_file)");
my $query_find_other_location = $db->prepare("SELECT 1 FROM hosts_files WHERE id_file = ? AND NOT (id_host = ? AND path = ?) LIMIT 1");

#indexations use a single transaction, so they would block each other if they were running at the same time
print "Waiting for other indexations to finish...";
my ($is_locked) = $db->selectrow_array("SELECT GET_LOCK(CONCAT(DATABASE(), '.indexation'), 86400)");
$is_locked or die "\nAnother indexation is still running\n";
print "Ok\n";

$indexer->init();

#indexation
print "Starting indexation...\n";
#use a single transaction to keep the previous files if indexation fails
$db->{AutoCommit} = 0;
remove_locations($path);
indexe($indexer, $path) or exit 1;
#remove files that are not located anywhere anymore
$db->do("DELETE files FROM files LEFT JOIN hosts_files ON hosts_files.id_file = files.id WHERE hosts_files.id_file IS NULL");
$db->commit();
print "Indexation terminated";

if($number_files > 0 || $number_indexed_files > 0) {
	print "\n$number_files files found";
	print "\n$number_indexed_files files indexed successfully!";
	print "\n$number_duplicates duplicates found\n";
}
else {
	print "\nNo file found\n";
}
if($number_unreadable_folders > 0) {
	print "$number_unreadable_folders folders could not be read\n";
}

$db->disconnect();

$indexer->end();

#return false if the folder can't be read
sub indexe {
	my $indexer = $_[0];
	my $path = $_[1];
	my $list = $indexer->list($path);
	if(!defined $list) {
		return 0;
	}

	foreach my $element (@{$list}) {
		my %file = %{$element};
		if($file{"folder"} == 1) {
			if(!indexe($indexer, $indexer->addToPath($path, $file{"name"}))) {
				$number_unreadable_folders++;
			}
		}
		else {
			print "\t".$file{"name"};
			#raw names are only required to browse folders
			$file{"name"} = decode_text($file{"name"});
			$file{"extension"} = defined $file{"extension"} ? lc decode_text($file{"extension"}) : undef;
			$file{"path"} = $indexer->addToPath(decode_text($path), $file{"name"});
			#retrieve file type
			my $extension = $file{"extension"} // "";
			$file{"type"} = $types{$extension} // "unknown";
			#check if file has a known extension and type
			if((!@filter_extensions || grep ($_ eq $extension, @filter_extensions)) && (!@filter_types || grep ($_ eq $file{"type"}, @filter_types))) {
				if(defined $file{"size"}) {
					index_file(\%file);
				}
				else {
					#size is unknown for files that can't be accessed, such as broken links
					print " > Not accessible";
				}
			}
			else {
				print " > Not indexed";
			}
			print "\n";
			$number_files++;
		}
	}
	return 1;
}

#file systems and FTP servers provide bytes whereas the database driver expects text
sub decode_text {
	my $bytes = $_[0];
	if(!defined $bytes) {
		return undef;
	}
	my $text = eval { decode("UTF-8", $bytes, Encode::FB_CROAK | Encode::LEAVE_SRC) };
	#fall back to an encoding that accepts any byte to keep different names distinct
	return defined $text ? $text : decode("ISO-8859-1", $bytes);
}

#remove the locations inside the folder that will be replaced by this indexation
sub remove_locations {
	my $prefix = decode_text($indexer->addToPath($_[0], ""));
	my $query = "DELETE hosts_files FROM hosts_files JOIN files ON files.id = hosts_files.id_file WHERE id_host = ? AND LEFT(path, CHAR_LENGTH(?)) = ?";
	#keep files that are ignored by filters
	if(@filter_extensions) {
		$query .= " AND files.extension IN (" . join(", ", map { "?" } @filter_extensions) . ")";
	}
	if(@filter_types) {
		$query .= " AND files.type IN (" . join(", ", map { "?" } @filter_types) . ")";
	}
	$db->do($query, undef, $host_id, $prefix, $prefix, @filter_extensions, @filter_types);
}

#store the location of the file, and the file itself if it has never been found anywhere
sub index_file {
	my %file = %{$_[0]};
	my ($file_id) = $db->selectrow_array($query_find_file, undef, $file{"name"}, $file{"size"});
	if(!defined $file_id) {
		$query_add_file->execute($file{"name"}, $file{"size"}, $file{"extension"}, $file{"type"});
		$file_id = $db->last_insert_id(undef, undef, 'files', 'id');
	}
	$query_add_location->execute($host_id, $file_id, $file{"path"});
	print " > Indexed";
	$number_indexed_files++;

	if($db->selectrow_array($query_find_other_location, undef, $file_id, $host_id, $file{"path"})) {
		print " > Duplicate spotted";
		$number_duplicates++;
	}
}
