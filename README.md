<p align="center"><img src="docs/header.svg" width="100%" alt="Night. A database sleeps under the moon while dated backup files stack up next to it."></p>

# MySQL and MariaDB autobackup for Windows and Linux

There are two kinds of server owners: those who have backups, and those who are about to want some.

This dumps your MySQL or MariaDB database into a dated `.sql` file: a batch file on Windows, a bash script on Linux. Put it on a schedule once and forget about it, in the good way.

- **One double-click, one file:** `shop_2026-12-26_03-00-00.sql`
- **One database or all of them**
- **Cleans up after itself:** deletes backups older than the number of days you choose, and only after a new backup has worked
- **A broken dump is never saved as a backup.** If `mysqldump` fails, you get an error in the log instead of half a file that looks fine
- **Finds `mysqldump` or `mariadb-dump` for you** in the usual places
- **Zips the result** if you want that, with 7-Zip on Windows and gzip on Linux

[Windows](#windows) · [Linux](#linux) · [Settings](#settings) · [Getting your data back](#getting-your-data-back) · [When it does not work](#when-it-does-not-work)

## Windows

You need Windows 10, 11 or Server 2016 and newer, and a MySQL or MariaDB database you can log in to.

1. [Download the ZIP](https://github.com/Korivash/mySQL-Autobackup-script/archive/refs/heads/main.zip) and unpack it somewhere permanent, for example `C:\Backups\mysql`.
2. Copy `config.example.bat` to `config.bat`.
3. Open `config.bat` in Notepad and fill in your login and the name of the database.
4. Double-click `backup.bat`.

Your backup is in the folder `backup files`. What happened is in `backup_log.txt`.

**Every night at 3:00:** open a Command Prompt as Administrator and change the path to yours:

```bat
schtasks /create /tn "MySQL backup" /tr "\"C:\Backups\mysql\backup.bat\"" /sc daily /st 03:00 /ru SYSTEM
```

It runs even if nobody is logged in. To test it right away:

```bat
schtasks /run /tn "MySQL backup"
```

## Linux

You need bash and the client tools of your database (`mariadb-client` or `mysql-client`; on the database server itself they are usually there already). No root needed.

1. Get it, and copy the two example files. The second line makes `login.cnf` readable for you only; the script refuses to work with a login that others can read.

   ```bash
   git clone https://github.com/Korivash/mySQL-Autobackup-script ~/mysql-backup && cd ~/mysql-backup
   install -m 600 login.example.cnf login.cnf
   cp config.example.sh config.sh
   ```

2. Write the user and the password into `login.cnf`, and the name of the database into `config.sh`.
3. Run it:

   ```text
   $ ./backup.sh
   ===== Backup run started =====
   Using /usr/bin/mysqldump
   Backing up to /home/runner/mysql-backup/backup files/shop_2026-12-27_07-37-41.sql
   Backup finished: /home/runner/mysql-backup/backup files/shop_2026-12-27_07-37-41.sql (4.0K)
   ```

**Every night at 3:00, with systemd.** If your copy is not in `~/mysql-backup`, change the path in `mysql-backup.service` first.

```bash
mkdir -p ~/.config/systemd/user
cp systemd/mysql-backup.* ~/.config/systemd/user/
systemctl --user enable --now mysql-backup.timer
sudo loginctl enable-linger "$USER"
```

The last line lets it run while you are logged out; it is the only one that may need `sudo`. If the machine was off at 3:00, the backup is made at the next start. To test it right away: `systemctl --user start mysql-backup.service`

**Or with cron:** `crontab -e`, and add

```cron
0 3 * * * "$HOME/mysql-backup/backup.sh" >/dev/null
```

The exit code is `0` if the backup worked, `1` if it failed, `2` if something in the setup is wrong and `3` if another backup is still running.

## Settings

They are in `config.bat` on Windows and in `config.sh` on Linux. Git ignores these files and `login.cnf`, so your password stays with you.

| Setting | What it does |
|---|---|
| `DB_HOST`, `DB_PORT` | Where the database is. Default: `localhost` and the usual port |
| `DB_USER`, `DB_PASSWORD` | The login. On Linux it is in `login.cnf` instead |
| `DB_NAME` | The database to back up. Empty means all of them |
| `BACKUP_DIR` | Where the files go |
| `RETENTION_DAYS` | Delete backups older than this. `0` keeps everything |
| `COMPRESS` | `1` zips each backup, with [7-Zip](https://www.7-zip.org/) on Windows and gzip on Linux |
| `SEVENZIP_PATH` | Windows: where `7z.exe` is |
| `LOGIN_FILE` | Linux: another place for `login.cnf` |
| `MYSQLDUMP_PATH` | Full path to `mysqldump` or `mariadb-dump`, if it is not found by itself |
| `MYSQLDUMP_AUTOINSTALL` | Windows: `1` installs [Chocolatey](https://chocolatey.org/) and its `mariadb.portable` package if there is no `mysqldump` on the machine. Needs an Administrator window. `0` just reports the problem |

Keep the quotes around each setting. In `config.bat`, a `%` in a password has to be written as `%%`. In `login.cnf`, a `\` has to be written as `\\`.

**What gets deleted:** only files with this script's own names, `<DB_NAME>_2026-12-26_03-00-00.sql`, also with `.zip` or `.gz` at the end. Every other file in the folder stays, and so do backups of another database. If you change `DB_NAME`, or still have files from the very first version of this script (`shop_20262612_030000.sql`), delete the old ones by hand.

**A tip:** do not use `root`. A user that can only read is enough:

```sql
CREATE USER 'backup'@'localhost' IDENTIFIED BY 'a-long-password';
GRANT SELECT, SHOW VIEW, TRIGGER, EVENT, LOCK TABLES, PROCESS ON *.* TO 'backup'@'localhost';
```

Stored procedures need one more right, and it depends on your database: `SHOW CREATE ROUTINE` on MariaDB 11.3 and newer, `SHOW_ROUTINE` on MySQL 8.0.20 and newer. If your MySQL runs with `gtid_mode=ON`, as MySQL 9.7 does without any settings, add `FLUSH_TABLES` too.

## Getting your data back

A backup you have never restored is a wish. Try this once, on a test machine, before you need it:

```bat
mysql -u root -p < "backup files\shop_2026-12-26_03-00-00.sql"
```

It is the same on Linux, with a `/` in the path. If the backup ends in `.gz`:

```bash
gzip -dc "backup files/shop_2026-12-26_03-00-00.sql.gz" | mysql -u root -p
```

The file contains `CREATE DATABASE` and `USE`, so it goes back into a database with the same name and **replaces the tables that are there**.

## When it does not work

Look in `backup_log.txt` first. The error from `mysqldump` is in there, word for word.

| Message | What to do |
|---|---|
| `Access denied for user` | Wrong user or password. On Windows, check for a `%` that has to be `%%` |
| `other users can get at .../login.cnf` | `chmod 600 login.cnf` |
| `the dump stops in the middle` | `mysqldump` said it was done, but the end is missing. Look at the lines above it in the log |
| `mysqldump/mariadb-dump could not be found` | Install the client tools, or set `MYSQLDUMP_PATH` |
| `Can't connect to server` | The database is not running, or `DB_HOST` / `DB_PORT` are wrong |
| `Couldn't execute 'SHOW ...'` or `'FLUSH ...'` | The database user is missing a right, see the tip above |
| Works by double-click, not in the Task Scheduler | The task's user cannot reach the folder. Do not keep the backups on a mapped drive letter |
| `GTID_PURGED cannot be changed` while restoring | The backup is from version 2.0.0 or older. Delete the `SET @@GLOBAL.GTID_PURGED=...;` statement near the top of the file. Newer backups do not have it |
| `Unknown command '\-'` while restoring | The dump is from a new MariaDB and the client is old. Restore it with the `mariadb` client of the same version |

## Good to know

- The password never shows up in the list of running processes. On Windows it goes to `mysqldump` through an environment variable, on Linux `mysqldump` reads `login.cnf` itself. Both files hold it as plain text, so keep the folder private.
- A backup on the same disk does not survive that disk. Copy it somewhere else from time to time.
- The dump uses `--single-transaction`: InnoDB tables are copied without locking your players or customers out.

## What is in here

| File | |
|---|---|
| `backup.bat`, `backup.sh` | The backup, for Windows and for Linux |
| `resolve-mysqldump.ps1` | Windows: looks for `mysqldump`, installs it if you allowed that |
| `remove-old-backups.ps1` | Windows: deletes backups that are too old |
| `config.example.bat`, `config.example.sh`, `login.example.cnf` | Settings to copy |
| `systemd/` | The timer for Linux |
| `tests/` | Back up, delete, restore and compare on MySQL 8.0, 8.4 and 9 and MariaDB 10.11, 11.8 and 12, plus wrong passwords, full disks and broken dumps. Needs a throwaway server; `test-backup.ps1` needs none |

## License

[MIT](LICENSE)
