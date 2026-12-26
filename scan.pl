#!/usr/bin/perl
use strict;
use warnings;

use Net::Ping;
use Path::Tiny;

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

scan($netmask);
save_hosts();

my @hosts;

sub scan {
	my $ip = $_[0];
	my $ping = Net::Ping->new();

	my @date = gmtime(time);
	my $month = $date[4] + 1;
	my $year = $date[5] + 1900;
	print "Start scan at $date[3]/$month/$year $date[2]:$date[1]:$date[0]\n";

	my @ip = split /\./, $ip;
	print "Netmask: $ip[0]:$ip[1]:$ip[2]:$ip[3]\n";

	for(my $k = 0; $k < 4; $k++) {
		#test if netmask segment is a star
		if($ip[$k] eq '*') {
			#try all ip matching netmask
			for(my $i = 1; $i < 254; $i++) {
				$ip = "";
				$ip = ($k eq 0) ? $ip.$i.'.' : $ip.$ip[0].'.';
				$ip = ($k eq 1) ? $ip.$i.'.' : $ip.$ip[1].'.';
				$ip = ($k eq 2) ? $ip.$i.'.' : $ip.$ip[2].'.';
				$ip = ($k eq 3) ? $ip.$i : $ip.$ip[3];
				print $ip."...";
				if($ping->ping($ip, 1)) {
					push(@hosts, $ip);
					print " > Ok";
				}
				else {
					print " > Not reachable";
				}
				print "\n";
			}
		}
	}
	print "Found scalar(@hosts) hosts\n";

	$ping->close();
}

sub save_hosts {
	#database connection
	my $db = $database->connect();

	foreach my $host (@hosts) {
		$db->do("INSERT INTO hosts (name) VALUES ($host)");
	}
	$db->disconnect();
}
