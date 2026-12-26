# Scanlan
Scanlan is a collection of Perl scripts used to scan the files shared by the computers of a local network. The details of every file that has been discovered are stored in a database. A file found in several places, on the same computer or on different ones, is stored only once along with all its locations.

Scanlan has separate host-discovery and file-indexing scripts. Host discovery probes IPv4 address patterns and records responsive hosts, while file indexing handles local directories and FTP servers. Automatically discovering shared files over FTP or SMB is not implemented.

*Host discovery is limited to probing address patterns; finding shared folders and indexing discovered hosts are not implemented.*

## Setup
First, install required Perl libraries, and `nmap` to discover hosts, with the following command:
```
sudo apt-get install libpath-tiny-perl libconfig-tiny-perl liburi-perl libdbi-perl libdbd-mariadb-perl nmap
```

Scanlan requires MariaDB 10.10 or later. From the project root, create the SQL database and its tables using an account with permission to create databases and tables:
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

### `index.pl`
This script indexes the files of a folder. To index local files, provide the absolute or relative directory path as a parameter. To index an FTP server, use `--uri` followed by an FTP URI (for example `ftp://user:password@server:21/shared`).

Files are considered identical when they have the same name, regardless of its case, and the same size. Their contents are not compared.

Folders that can't be read are reported and skipped. Symbolic links to folders are not followed, but links to files are indexed.

Index a folder again to update the database. The files previously found in this folder are replaced by the ones that are found, so files located in subfolders that can't be read anymore are removed. With the `--extension` or `--type` options, only the files that match them are replaced. If the indexation fails, the database is not modified.

Only one indexation runs at a time. If another one is already running, the script waits for it to finish.

#### Options
* `--extension`: index only files with the specified extension, regardless of its case. May be repeated.
* `--type`: index only files with the specified type. Available types are stored in the `extensions` table. May be repeated.
* `--uri`: interpret the parameter as a URI.

When both extension and type filters are provided, a file must match both. Repeated values within a filter are alternatives.

#### Examples
```
perl index.pl --extension=jpg /home/user
perl index.pl --type=music --extension=ogg /home/user/music
perl index.pl --extension=html --extension=js --extension=php --extension=css /var/www
perl index.pl --type=video --uri 'ftp://user:password@server:21/shared'
```

### `similar.pl`
This script lists similar files, which are files with the same name and approximately the same size, with all their locations. They may be different versions of the same file. It only reads the database, so files must be indexed first.

#### Options
* `--approximation`: difference of size allowed between similar files (default: `0.05`, or 5%).

#### Examples
```
perl similar.pl
perl similar.pl --approximation=0.1
```

### `scan.pl`
This script discovers the hosts that respond on the network. Provide an IPv4 address as a parameter, in which any number can be replaced by `*`. Discovered hosts are recorded in the database, but they are not automatically scanned for shared files.

#### Examples
```
perl scan.pl 192.168.1.10
perl scan.pl '192.168.1.*'
```
