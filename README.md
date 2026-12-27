<p align="center"><img src="docs/header.svg" width="100%" alt="Night. A database sleeps under the moon while dated backup files stack up next to it."></p>

# MySQL and MariaDB autobackup for Windows

There are two kinds of server owners: those who have backups, and those who are about to want some.

This is a batch file that dumps your MySQL or MariaDB database into a dated `.sql` file. Put it in the Windows Task Scheduler once and forget about it, in the good way.

- **One double-click, one file:** `shop_2026-12-26_03-00-00.sql`
- **One database or all of them**
- **Cleans up after itself:** deletes backups older than the number of days you choose, and only after a new backup has worked
- **A broken dump is never saved as a backup.** If `mysqldump` fails, you get an error in the log instead of half a file that looks fine
- **Finds `mysqldump` for you** in the usual MariaDB and MySQL folders
- **Zips the result** if you have 7-Zip and want that

## Set it up

You need Windows 10, 11 or Server 2016 and newer, and a MySQL or MariaDB database you can log in to.

1. [Download the ZIP](https://github.com/Korivash/mySQL-Autobackup-script/archive/refs/heads/main.zip) and unpack it somewhere permanent, for example `C:\Backups\mysql`.
2. Copy `config.example.bat` to `config.bat`.
3. Open `config.bat` in Notepad and fill in your login and the name of the database.
4. Double-click `backup.bat`.

Your backup is in the folder `backup files`. What happened is in `backup_log.txt`.

## Let it run every night

Open a Command Prompt as Administrator and change the path to yours:

```bat
schtasks /create /tn "MySQL backup" /tr "\"C:\Backups\mysql\backup.bat\"" /sc daily /st 03:00 /ru SYSTEM
```

That runs it every night at 3:00, even if nobody is logged in. To test it right away:

```bat
schtasks /run /tn "MySQL backup"
```

## Settings

Everything is in `config.bat`. It is ignored by git, so your password stays with you.

| Setting | What it does |
|---|---|
| `DB_HOST`, `DB_PORT` | Where the database is. Default: `localhost`, `3306` |
| `DB_USER`, `DB_PASSWORD` | The login |
| `DB_NAME` | The database to back up. Empty means all of them |
| `BACKUP_DIR` | Where the files go |
| `RETENTION_DAYS` | Delete backups older than this. `0` keeps everything |
| `COMPRESS` | `1` zips each backup with [7-Zip](https://www.7-zip.org/) |
| `SEVENZIP_PATH` | Where `7z.exe` is |
| `MYSQLDUMP_PATH` | Full path to `mysqldump.exe` or `mariadb-dump.exe`, if it is not found by itself |
| `MYSQLDUMP_AUTOINSTALL` | `1` installs [Chocolatey](https://chocolatey.org/) and its `mariadb.portable` package if there is no `mysqldump` on the machine. Needs an Administrator window. `0` just reports the problem |

Keep the quotes around each setting. A `%` in a password has to be written as `%%`.

**A tip:** do not use `root`. A user that can only read is enough:

```sql
CREATE USER 'backup'@'localhost' IDENTIFIED BY 'a-long-password';
GRANT SELECT, SHOW VIEW, TRIGGER, EVENT, LOCK TABLES, PROCESS ON *.* TO 'backup'@'localhost';
```

Stored procedures need one more right, and it depends on your database: `SHOW CREATE ROUTINE` on MariaDB 11.3 and newer, `SHOW_ROUTINE` on MySQL 8.0.20 and newer.

## Getting your data back

A backup you have never restored is a wish. Try this once, on a test machine, before you need it:

```bat
mysql -u root -p < "backup files\shop_2026-12-26_03-00-00.sql"
```

The file contains `CREATE DATABASE` and `USE`, so it goes back into a database with the same name and **replaces the tables that are there**.

## When it does not work

Look in `backup_log.txt` first. The error from `mysqldump` is in there, word for word.

| Message | What to do |
|---|---|
| `Access denied for user` | Wrong user or password. Check for a `%` that has to be `%%` |
| `mysqldump/mariadb-dump could not be found` | Set `MYSQLDUMP_PATH` in `config.bat` |
| `Can't connect to server` | The database is not running, or `DB_HOST` / `DB_PORT` are wrong |
| `Couldn't execute 'SHOW ...'` | The database user is missing a right, see the tip above |
| Works by double-click, not in the Task Scheduler | The task's user cannot reach the folder. Do not keep the backups on a mapped drive letter |
| `Unknown command '\-'` while restoring | The dump is from a new MariaDB and the client is old. Restore it with the `mariadb` client of the same version |

## Good to know

- The password goes to `mysqldump` through an environment variable, so it does not show up in the list of running processes. It is stored as plain text in `config.bat`, so keep that folder private.
- A backup on the same disk does not survive that disk. Copy it somewhere else from time to time.
- The dump uses `--single-transaction`: InnoDB tables are copied without locking your players or customers out.

## What is in here

| File | |
|---|---|
| `backup.bat` | The backup |
| `resolve-mysqldump.ps1` | Looks for `mysqldump`, installs it if you allowed that |
| `config.example.bat` | Settings to copy |
| `tests/test-backup.ps1` | Runs the script against a stand-in for `mysqldump`; no database needed |

## License

[MIT](LICENSE)
