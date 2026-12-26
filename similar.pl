#!/usr/bin/perl
use strict;
use warnings;

use Path::Tiny;
use Getopt::Long;

#load local dependencies
use lib path($0)->absolute->sibling("lib")->stringify;

use Database;

#relative difference of size allowed between similar files
my $approximation = 0.05;

GetOptions("approximation=f" => \$approximation) or exit 1;

if($approximation < 0 || $approximation >= 1) {
	print STDERR "Approximation must be between 0 (included) and 1 (excluded)\n";
	exit 1;
}

#names and paths are retrieved as text
binmode(STDOUT, ":encoding(UTF-8)");

my $db = Database->new()->connect();

#retrieve all locations of files for which there is another file with the same name and approximately the same size
#files with the same name are sorted by size, so comparing each file with the previous and next ones is enough
my $query = $db->prepare("
	SELECT sorted_files.name, sorted_files.size, hosts.name, hosts_files.path
	FROM (
		SELECT id, name, size, LAG(size) OVER same_name AS previous_size, LEAD(size) OVER same_name AS next_size
		FROM files
		WINDOW same_name AS (PARTITION BY name ORDER BY size)
	) AS sorted_files
	JOIN hosts_files ON hosts_files.id_file = sorted_files.id
	JOIN hosts ON hosts.id = hosts_files.id_host
	WHERE previous_size >= size * (1 - ?) OR size >= next_size * (1 - ?)
	ORDER BY sorted_files.name, sorted_files.size, hosts.name, hosts_files.path
");
$query->execute($approximation, $approximation);

my $number_names = 0;
my $previous_name;
while(my ($name, $size, $host, $path) = $query->fetchrow_array()) {
	#the same name may be written with a different case
	if(!defined $previous_name || lc $name ne lc $previous_name) {
		print "$name\n";
		$previous_name = $name;
		$number_names++;
	}
	print "\t$size bytes\t$host\t$path\n";
}
print "$number_names names shared by similar files\n";

$db->disconnect();
