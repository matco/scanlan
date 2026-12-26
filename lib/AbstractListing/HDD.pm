package AbstractListing::HDD;

use strict;
use warnings;

use IO::Dir;
use Sys::Hostname ();

sub new {
	my $self = {};
	bless($self);
	return $self;
}

sub init {
	return 0;
}

sub list {
	my ($self, $path) = @_;
	my @results;
	my $list = IO::Dir->new($path);
	if(!defined($list)) {
		warn "Unable to read folder $path : $!\n";
		return undef;
	}
	while(defined(my $name = $list->read)) {
		#ignore links to folders, as they may create loops
		if($name ne "." && $name ne ".." && !(-l "$path/$name" && -d "$path/$name")) {
			my @extension = $name =~ /\.([^\.]*$)/;
			my $folder = (-d "$path/$name" ) ? 1 : 0;
			my $size = -s "$path/$name";
			push(@results, {"name" => $name, "extension" => $extension[0], "folder" => $folder, "size" => $size});
		}
	}
	return \@results;
}

sub getHost {
	return Sys::Hostname::hostname();
}

sub addToPath {
	my ($self, $path, $name) = @_;
	return $path eq "/" ? "/$name" : "$path/$name";
}

sub end {
	my $self = shift;
}

sub DESTROY {
	end();
}

1;
