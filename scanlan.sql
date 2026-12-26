CREATE TABLE hosts (
	id INT UNSIGNED NOT NULL AUTO_INCREMENT,
	name VARCHAR(255) NOT NULL,
	ip VARCHAR(15),
	port SMALLINT(5) UNSIGNED,
	PRIMARY KEY (id),
	UNIQUE KEY hostname (name)
);

-- a file is identified by its name, ignoring case but not accents, and its size
CREATE TABLE files (
	id INT UNSIGNED NOT NULL AUTO_INCREMENT,
	name VARCHAR(255) COLLATE utf8mb4_uca1400_nopad_as_ci NOT NULL,
	size BIGINT UNSIGNED NOT NULL,
	extension VARCHAR(255),
	type VARCHAR(100) NOT NULL,
	PRIMARY KEY (id),
	UNIQUE KEY file (name, size)
) DEFAULT CHARSET=utf8mb4;

-- locations of the files, with the full path including the name of the file as written on the host
CREATE TABLE hosts_files (
	id_host INT UNSIGNED NOT NULL,
	id_file INT UNSIGNED NOT NULL,
	path TEXT COLLATE utf8mb4_nopad_bin NOT NULL,
	UNIQUE KEY location (id_host, path),
	FOREIGN KEY (id_host) REFERENCES hosts (id),
	FOREIGN KEY (id_file) REFERENCES files (id)
) DEFAULT CHARSET=utf8mb4;

CREATE TABLE extensions (
	extension VARCHAR(255) NOT NULL,
	type VARCHAR(100) NOT NULL,
	PRIMARY KEY (extension)
);

-- fill extensions table with well known extensions
INSERT INTO extensions VALUES ('7z','archive');
INSERT INTO extensions VALUES ('cab','archive');
INSERT INTO extensions VALUES ('rar','archive');
INSERT INTO extensions VALUES ('rpm','archive');
INSERT INTO extensions VALUES ('tar','archive');
INSERT INTO extensions VALUES ('zip','archive');

INSERT INTO extensions VALUES ('doc','document');
INSERT INTO extensions VALUES ('txt','document');
INSERT INTO extensions VALUES ('xml','document');

INSERT INTO extensions VALUES ('exe','executable');
INSERT INTO extensions VALUES ('msi','executable');

INSERT INTO extensions VALUES ('bmp','image');
INSERT INTO extensions VALUES ('gif','image');
INSERT INTO extensions VALUES ('jpeg','image');
INSERT INTO extensions VALUES ('jpg','image');
INSERT INTO extensions VALUES ('png','image');
INSERT INTO extensions VALUES ('tiff','image');

INSERT INTO extensions VALUES ('iso','iso');
INSERT INTO extensions VALUES ('mds','iso');
INSERT INTO extensions VALUES ('nrg','iso');

INSERT INTO extensions VALUES ('mp3','music');
INSERT INTO extensions VALUES ('m4a','music');
INSERT INTO extensions VALUES ('ogg','music');
INSERT INTO extensions VALUES ('wma','music');

INSERT INTO extensions VALUES ('avi','video');
INSERT INTO extensions VALUES ('mpeg','video');
INSERT INTO extensions VALUES ('mpg','video');

INSERT INTO extensions VALUES ('asp','web');
INSERT INTO extensions VALUES ('css','web');
INSERT INTO extensions VALUES ('html','web');
INSERT INTO extensions VALUES ('js','web');
INSERT INTO extensions VALUES ('php','web');
