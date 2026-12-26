# Scanlan
Scanlan is a collection of Perl scripts used to scan the files shared by the computers of a local network. The details of every file that has been discovered are stored in a database. Scanlan is able to detect similar files.

Scanlan has separate host-discovery and file-indexing scripts. Host discovery probes IPv4 address patterns and records responsive hosts, while file indexing handles local directories and FTP servers. Automatically discovering shared files over FTP or SMB is not implemented.

*Host discovery is limited to probing address patterns; finding shared folders and indexing discovered hosts are not implemented.*

## Setup
First, install required Perl libraries, and `nmap` to discover hosts, with the following command:
```
sudo apt-get install libpath-tiny-perl libconfig-tiny-perl liburi-perl libdbi-perl libdbd-mariadb-perl nmap
```

From the project root, create the SQL database and its tables using an account with permission to create databases and tables:
```
mariadb -u db_user -p -e "CREATE DATABASE scanlan CHARACTER SET utf8mb4"
mariadb -u db_user -p scanlan < scanlan.sql
```

Finally, configure the connection with the credentials of a database user that can read and write the `scanlan` database. The default values are stored in `config.ini` at the project root:
```
[database]
host=db_host
port=db_port
user=db_user
password=db_password
name=db_name
```

To connect to a local database over TCP using the configured port, set `host` to `127.0.0.1`. With `localhost`, the driver normally uses a Unix socket instead, so the TCP port does not select the connection endpoint.

### Environment variables
Each value of `config.ini` can be overridden by an environment variable: `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER` and `DB_PASSWORD`. This allows deploying the project without modifying `config.ini`.

For example, on a server, store the variables in a file that only the user running Scanlan can read, such as `/etc/scanlan.env`:
```
DB_HOST='127.0.0.1'
DB_PORT='3306'
DB_NAME='scanlan'
DB_USER='db_user'
DB_PASSWORD='db_password'
```

This file can be used as an `EnvironmentFile` in a systemd service. To run a script manually, export the variables first:
```
set -a; . /etc/scanlan.env; set +a
perl index.pl /home/user
```

The scripts display the user, host, port and name of the database when they connect to it.

## Usage
*Host discovery and file indexing are separate operations.*

Use `index.pl` to index files. To index local files, provide the absolute or relative directory path as a parameter. To index an FTP server, use `--uri` followed by an FTP URI (for example `ftp://user:password@server:21/shared`).

To discover responsive hosts, run `scan.pl` with an IPv4 address pattern, such as `perl scan.pl '192.168.1.*'`. It records discovered hosts in the database but does not automatically scan them for shared files.

Folders that can't be read are reported and skipped.

### Options
* `--extension`: index only files with the specified extension, regardless of its case. May be repeated.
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
