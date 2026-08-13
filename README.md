# MariaDB Backup Script (Windows / .bat)

A simple, configurable batch script to back up a MariaDB (or MySQL) database
on Windows using `mysqldump`. Designed to be safe to publish on GitHub —
your real credentials live in a local `config.bat` file that is excluded
from version control.

## Requirements

- Windows with PowerShell available (ships with every supported version;
  used only to locate/install `mysqldump`, not to run the backup itself).
- `mysqldump.exe` (or `mariadb-dump.exe`), which ships with any MariaDB/MySQL
  server or client install, typically at
  `C:\Program Files\MariaDB <version>\bin\mysqldump.exe`. **You don't need to
  install this yourself** — if it can't be found, `backup.bat` installs a
  portable MariaDB client automatically (see below).
- (Optional) [7-Zip](https://www.7-zip.org/) if you want compressed backups.

## Setup

1. Copy `config.example.bat` to `config.bat` in the same folder.
2. Open `config.bat` and fill in your database details:
   - `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD`
   - `DB_NAME` (leave blank to back up every database on the server)
   - `MYSQLDUMP_PATH` if `mysqldump` isn't on your system PATH
3. Double-click `backup.bat`, or run it from a terminal:
   ```
   backup.bat
   ```

Backups are written to the `backup files` folder as timestamped `.sql`
files, e.g. `mydb_2026-08-12_15-30-00.sql`.

## Auto-installing mysqldump

On each run, `backup.bat` calls `resolve-mysqldump.ps1` to locate
`mysqldump.exe` / `mariadb-dump.exe`, in order:

1. The path in `MYSQLDUMP_PATH` (`config.bat`).
2. The system `PATH`.
3. Common install folders (`Program Files\MariaDB*`, `Program Files\MySQL\MySQL Server*`, etc.).
4. If still not found and `MYSQLDUMP_AUTOINSTALL=1` (the default): installs
   [Chocolatey](https://chocolatey.org/) if needed, then
   `choco install mariadb.portable` — a portable MariaDB client with no
   server/service, just the command-line tools. This step needs an
   elevated (Administrator) shell and internet access.

Every step is written to `backup_log.txt`, so if a run fails on a fresh VPS,
that log will show exactly which of the above steps failed (e.g. "not
running as Administrator", "no internet access", DNS/firewall errors from
Chocolatey, etc.) rather than just a generic mysqldump error.

## Configuration options (`config.bat`)

| Setting          | Description                                              |
|------------------|------------------------------------------------------------|
| `DB_HOST`        | Database server hostname or IP                            |
| `DB_PORT`        | Database port (default `3306`)                            |
| `DB_USER`        | Database username                                          |
| `DB_PASSWORD`    | Database password                                          |
| `DB_NAME`        | Database to back up, or blank for all databases            |
| `BACKUP_DIR`     | Folder where `.sql` files are saved                        |
| `RETENTION_DAYS` | Delete backups older than this many days (`0` = keep all)  |
| `COMPRESS`       | `1` to zip each backup with 7-Zip, `0` to leave as `.sql`   |
| `SEVENZIP_PATH`  | Path to `7z.exe`, only used if `COMPRESS=1`                |
| `MYSQLDUMP_PATH` | Path to `mysqldump.exe` / `mariadb-dump.exe`                |
| `MYSQLDUMP_AUTOINSTALL` | `1` to auto-install mysqldump via Chocolatey if missing, `0` to just fail |

## Automating it (Task Scheduler)

1. Open **Task Scheduler** → **Create Task**.
2. **Triggers**: add a daily/weekly schedule.
3. **Actions**: run `backup.bat`, with **Start in** set to this folder
   (so it can find `config.bat`).
4. Run whether the user is logged on or not, if you want it to work
   unattended.

## Notes

- `config.bat` is git-ignored so your password never gets committed.
  Only `config.example.bat` (with placeholder values) is tracked.
- The `backup files` folder's contents are also git-ignored — only the
  folder itself is tracked, via `.gitkeep`.
- Each run appends detailed, timestamped progress to `backup_log.txt`:
  config load, mysqldump resolution/install steps, the mysqldump command's
  own error output (if any), success/failure, and the final file path.
- `resolve-mysqldump.ps1` must stay next to `backup.bat` — it's called with
  a relative path and does the mysqldump lookup/auto-install.
