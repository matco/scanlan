package AbstractListing::FTP;

use strict;
use warnings;

use Net::FTP;

sub new {
	my $class = shift;
	my $self = {};
	$self->{HOST} = $_[0];
	$self->{PORT} = $_[1];
	$self->{USER} = $_[2];
	$self->{PASSWORD} = $_[3];

	bless($self, $class);
	return $self;
}

sub init {
	my $self = shift;
	print "Connecting to FTP...";
	#in active mode, the server must be able to connect back to this computer
	$self->{CONNECTION} = Net::FTP->new($self->{HOST},Port => $self->{PORT},Passive => 1,Debug => 0) or die "\nUnable to connect to $self->{HOST}:$self->{PORT} : $@";
	$self->{CONNECTION}->login($self->{USER},$self->{PASSWORD}) or die "\nUnable to login : " . $self->{CONNECTION}->message;
	print "Ok\n";
	return 0;
}

sub list {
	my ($self, $path) = @_;
	my @results;
	my $files = $self->{CONNECTION}->cwd($path) ? $self->{CONNECTION}->dir() : undef;
	if(!defined $files) {
		chomp(my $message = $self->{CONNECTION}->message);
		#Net::FTP uses code 421 when the connection is lost, other folders can't be read either
		if($self->{CONNECTION}->code == 421) {
			die "Connection to FTP lost while reading folder $path : $message\n";
		}
		warn "Unable to read folder $path : $message\n";
		return undef;
	}
	foreach my $file (@$files) {
		my @properties = $file =~ /^([-d])([rwxstST-]{9})\s+.*?\s+(\d+)\s+(\w+\s+\d+\s+(?:\d{2}:\d{2}|\d{4}))\s+(.+)$/;
		if(@properties && $properties[4] ne "." && $properties[4] ne "..") {
			my @extension = $properties[4] =~ /\.([^\.]*$)/;
			my $folder = $properties[0] eq "d" ? 1 : 0;
			push(@results, {"name" => $properties[4], "extension" => $extension[0], "folder" => $folder, "size" => $properties[2]});
		}
	}
	return \@results;
}

sub getHost {
	my $self = shift;
	return $self->{HOST};
}

sub addFolderToPath {
	my ($self, $path, $folder) = @_;
	return $path eq "/" ? "/$folder" : "$path/$folder";
}

sub end {
	my $self = shift;
	if($self->{CONNECTION}) {
		$self->{CONNECTION}->quit();
		delete $self->{CONNECTION};
	}
}

sub DESTROY {
	my $self = shift;
	$self->end();
}

1;
