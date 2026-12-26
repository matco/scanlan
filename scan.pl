#!/usr/bin/perl
use strict;
use warnings;

use Path::Tiny;
use Socket qw(AF_INET inet_aton);

#load local dependencies
use lib path($0)->absolute->sibling("lib")->stringify;

use Database;

#netmask pattern
my $netmask_pattern = qr/\A(?:([0-9]{1,3}|\*)\.){3}([0-9]{1,3}|\*)\z/;

my $netmask = $ARGV[0];

if(!defined $netmask || !length $netmask) {
	print "Netmask is required\n";
	exit 1;
}

if($netmask !~ $netmask_pattern || grep { $_ ne '*' && $_ > 255 } split /\./, $netmask) {
	print "Netmask is invalid\n";
	exit 1;
}

#database configuration (loaded before the scan to detect errors early)
my $database = Database->new();

my @hosts;
scan($netmask);
save_hosts();

sub scan {
	my $ip = $_[0];

	my @date = gmtime(time);
	my $month = $date[4] + 1;
	my $year = $date[5] + 1900;
	print "Start scan at $date[3]/$month/$year $date[2]:$date[1]:$date[0]\n";

	#remove leading zeros, which would be ambiguous
	my $target = join('.', map { $_ eq '*' ? $_ : 0 + $_ } split /\./, $ip);
	print "Netmask: $target\n";

	#only discover hosts, without scanning their ports or resolving their names
	open(my $nmap, "-|", "nmap", "-sn", "-n", "-oG", "-", $target) or die "Unable to run nmap : $!\n";
	while(my $line = <$nmap>) {
		if($line =~ /^Host: (\S+) .*Status: Up/) {
			push(@hosts, $1);
			print "$1 > Ok\n";
		}
	}
	close($nmap) or die "Host discovery with nmap failed\n";
	print "Found " . scalar(@hosts) . " hosts\n";
}

sub save_hosts {
	#database connection
	my $db = $database->connect();

	my $query = $db->prepare("INSERT INTO hosts (name, ip) VALUES (?, ?) ON DUPLICATE KEY UPDATE ip = VALUES(ip)");
	foreach my $host (@hosts) {
		my $hostname = lc(gethostbyaddr(inet_aton($host), AF_INET) || $host);
		$query->execute($hostname, $host);
	}
	$db->disconnect();
}
