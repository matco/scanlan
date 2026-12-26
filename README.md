# Scanlan
Scanlan is a collection of Perl scripts used to scan the files shared by the computers of a local network. The details of every file that has been discovered are stored in a database. Scanlan is able to detect similar files.

In details, Scanlan scans all the computers of a LAN and tries to connect to them using the protocols FTP and SMB. Then, it creates an index of the files that are shared by these computers in an SQL database. It's designed to be run during a LAN party to facilitate the search and the download of shared files.

*Unfortunately, the part required to discover all computers of the network has never been finished. The latest version can only be used to index the files of a local file system or from an FTP host.*

## Setup
First, install required Perl libraries with the following command:
```
sudo apt-get install libpath-tiny-perl libconfig-tiny-perl liburi-perl libdbi-perl libdbd-mariadb-perl
```

From the project root, create the SQL database using an account with permission to create databases and tables:
```
mariadb -u db_user -p < scanlan.sql
```

The script creates a database named `scanlan`.

Finally, edit `config.ini` at the project root with the credentials of a database user that can read and write the `scanlan` database:
```
[database]
host=db_host
port=db_port
user=db_user
password=db_password
name=db_name
```

To connect to a local database over TCP using the configured port, set `host` to `127.0.0.1`. With `localhost`, the driver normally uses a Unix socket instead, so the TCP port does not select the connection endpoint.

## Usage
*Only the part of the project that scans the files is available.*

Run `index.pl` from the project root so it can find `config.ini`. To index local files, provide the directory path as a parameter. To index an FTP server, use `--uri` followed by an FTP URI (for example `ftp://user:password@server:21/shared`).

### Options
* `--extension`: index only files with the specified extension. May be repeated.
* `--type`: index only files with the specified type. Available types are stored in the `extensions` table. May be repeated.
* `--approximation`: relative size tolerance for potential duplicates (default: `0.05`, or 5%). Candidates are selected by filename and compared by size, not file contents; they are not guaranteed to be identical. The current comparison excludes the tolerance boundaries and zero-byte candidates.
* `--uri`: interpret the parameter as a URI.

When both extension and type filters are provided, a file must match both. Repeated values within a filter are alternatives.

### Examples
```
perl index.pl --extension=jpg /home/user
perl index.pl --type=music --extension=ogg --approximation=0.05 /home/user/music
perl index.pl --extension=html --extension=js --extension=php --extension=css /var/www
perl index.pl --type=video --uri 'ftp://user:password@server:21/shared'
```
