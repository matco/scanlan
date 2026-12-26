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
my $approximation = 0.05;
my $is_uri = 0;

GetOptions(
	"extension=s" => \@filter_extensions,
	"type=s" => \@filter_types,
	"approximation=f" => \$approximation,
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
$indexer->init();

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
my $query_add_file = $db->prepare("INSERT INTO files (name, size, extension, type, id_host, path) VALUES (?, ?, ?, ?, ?, ?)");
my $query_add_duplicate = $db->prepare("INSERT INTO duplicates VALUES (?, ?)");
my $query_duplicate = $db->prepare("SELECT id, size, path, id_host, name FROM files WHERE name = ? ORDER BY (id_host = ?) DESC");

#indexation
print "Starting indexation...\n";
#group insertions in transactions, committing each file separately is slow
$db->{AutoCommit} = 0;
indexe($indexer, $path) or exit 1;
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
			if(!indexe($indexer, $indexer->addFolderToPath($path, $file{"name"}))) {
				$number_unreadable_folders++;
			}
		}
		else {
			print "\t".$file{"name"};
			#raw names are only required to browse folders
			$file{"name"} = decode_text($file{"name"});
			$file{"extension"} = defined $file{"extension"} ? lc decode_text($file{"extension"}) : undef;
			$file{"path"} = decode_text($path);
			#retrieve file type
			my $extension = $file{"extension"} // "";
			my $type = $types{$extension} // "unknown";
			#check if file has a known extension and type
			if((!@filter_extensions || grep ($_ eq $extension, @filter_extensions)) && (!@filter_types || grep ($_ eq $type, @filter_types))) {
				#search for duplicates
				my $duplicate = check_duplicate(\%file);
				#exact same file is already in database
				if($duplicate == 0) {
					print " > Already in database";
				}
				else {
					#add file in database
					$query_add_file->execute($file{"name"}, $file{"size"}, $file{"extension"}, $type, $host_id, $file{"path"});
					print " > Indexed";
					$number_indexed_files++;
					if($duplicate > 0) {
						$query_add_duplicate->execute($db->last_insert_id(undef, undef, 'files', 'id'), $duplicate);
						print " > Duplicate spotted";
						$number_duplicates++;
					}
					#commit regularly to keep most of the files if indexation is interrupted
					if($number_indexed_files % 1000 == 0) {
						$db->commit();
					}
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

sub check_duplicate {
	my %file = %{$_[0]};
	#size is unknown for files that can't be accessed, such as broken links
	my $size = $file{"size"} // 0;
	#search a file with the same name in database
	$query_duplicate->execute($file{"name"}, $host_id);
	my $duplicate = -1;
	while(my @other_file = $query_duplicate->fetchrow_array()) {
		my $other_size = $other_file[1] // 0;
		#database collation ignores case and accents, so names must be compared again
		if($other_file[3] == $host_id && $other_file[4] eq $file{"name"} && $other_size == $size && $other_file[2] eq $file{"path"}) {
			#files are considered the same
			return 0;
		}
		my $min_size = $size * (1 - $approximation);
		my $max_size = $size * (1 + $approximation);
		if($other_size && $other_size > $min_size && $other_size < $max_size) {
			#files are considered as duplicates
			$duplicate = $other_file[0] if $duplicate == -1;
		}
	}
	return $duplicate;
}
