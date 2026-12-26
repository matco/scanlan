package Database;

use strict;
use warnings;

use Config::Tiny;
use DBI;
use Encode qw(decode);
use Path::Tiny;

my $config_path = path(__FILE__)->absolute->parent(2)->child("config.ini")->stringify;

sub new {
	my $class = shift;
	my $config = Config::Tiny->read($config_path, "utf8")
		or die "Unable to read $config_path : " . Config::Tiny->errstr . "\n";

	my $self = {};
	foreach my $key (qw(host port name user password)) {
		my $variable = "DB_" . uc $key;
		#environment variables take precedence over the configuration file
		my $value = defined $ENV{$variable} ? decode("UTF-8", $ENV{$variable}) : $config->{database}->{$key};
		#only the password can be empty
		if(!defined $value || (!length $value && $key ne "password")) {
			die "Missing database $key : set $variable or \"$key\" in the database section of $config_path\n";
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
