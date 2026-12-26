package Database;

use strict;
use warnings;

use Config::Tiny;
use DBI;
use Path::Tiny;

my $config_path = path(__FILE__)->absolute->parent(2)->child("config.ini")->stringify;

sub new {
	my $class = shift;
	my $config = Config::Tiny->read($config_path, "utf8")
		or die "Unable to read $config_path : " . Config::Tiny->errstr . "\n";

	my $self = {};
	foreach my $key (qw(host port name user password)) {
		my $value = $config->{database}->{$key};
		#only the password can be empty
		if(!defined $value || (!length $value && $key ne "password")) {
			die "Missing database $key : set \"$key\" in the database section of $config_path\n";
		}
		$self->{$key} = $value;
	}

	bless($self, $class);
	return $self;
}

sub connect {
	my $self = shift;
	my $target = "$self->{user}\@$self->{host}:$self->{port}/$self->{name}";
	print "Opening database connection to $target...";
	my $db = DBI->connect(
		"DBI:MariaDB:database=$self->{name};host=$self->{host};port=$self->{port}",
		$self->{user},
		$self->{password},
		{ RaiseError => 1, PrintError => 0 }
	);
	print "Ok\n";
	return $db;
}

1;
