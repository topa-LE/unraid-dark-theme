# Unraid Flash Backup Utility

![Version](https://img.shields.io/badge/version-1.1.0-blue)
![Execution](https://img.shields.io/badge/execution-manual-blue)
![Production Tests](https://img.shields.io/badge/production%20tests-7%2F7-brightgreen)
![Verification](https://img.shields.io/badge/verification-ZIP%20%2B%20SHA256-brightgreen)

A standalone Bash utility for creating complete and verified backups
of the Unraid boot device.

**Author:** topa-LE\
**Utility version:** 1.1.0\
**Execution environment:** Unraid terminal\
**Theme dependency:** None

[Back to repository README](../README.md) |
[View source code](../scripts/flash-backup.sh)

## Table of contents

- [Overview](#overview)
- [Features](#features)
- [Requirements](#requirements)
- [Quick start](#quick-start)
- [Architecture](#architecture)
- [Storage selection](#storage-selection)
- [Backup workflow](#backup-workflow)
- [Monitoring and timeouts](#monitoring-and-timeouts)
- [Backup directory structure](#backup-directory-structure)
- [Archive verification](#archive-verification)
- [Tested compatibility](#tested-compatibility)
- [Production benchmarks](#production-benchmarks)
- [Logging and troubleshooting](#logging-and-troubleshooting)
- [Security and privacy](#security-and-privacy)
- [Recovery considerations](#recovery-considerations)
- [Limitations](#limitations)

## Overview

The Flash Backup Utility creates a ZIP archive of the mounted
Unraid boot device at `/boot`.

It is designed for controlled, manual backup operations and can be
used independently of the Unraid Dark Theme.

The utility reads the boot device and writes the backup archive to
a suitable mounted storage destination. It does not install a theme,
perform operating system upgrades, or initiate a reboot.

It is an additional backup option, not a modification or replacement
of the native Unraid WebGUI backup implementation.

## Features

<table width="100%">
  <thead>
    <tr>
      <th width="350">Feature</th>
      <th width="662">Description</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td width="350" align="left">Complete flash backup</td>
      <td width="662" align="left">Includes hidden files and the <code>previous</code> directory</td>
    </tr>
    <tr>
      <td width="350" align="left">Single-pass archive creation</td>
      <td width="662" align="left">Uses ZIP with fast compression</td>
    </tr>
    <tr>
      <td width="350" align="left">Automatic storage selection</td>
      <td width="662" align="left">Selects a suitable mounted destination with sufficient free space</td>
    </tr>
    <tr>
      <td width="350" align="left">Manual destination</td>
      <td width="662" align="left">Allows an explicit supported destination</td>
    </tr>
    <tr>
      <td width="350" align="left">Unique backup directory</td>
      <td width="662" align="left">Preserves existing backup archives</td>
    </tr>
    <tr>
      <td width="350" align="left">Concurrent execution protection</td>
      <td width="662" align="left">Uses a utility-specific lock</td>
    </tr>
    <tr>
      <td width="350" align="left">Update safety checks</td>
      <td width="662" align="left">Refuses execution when conflicting update conditions are detected</td>
    </tr>
    <tr>
      <td width="350" align="left">Live progress</td>
      <td width="662" align="left">Reports monitored phase status approximately every five seconds</td>
    </tr>
    <tr>
      <td width="350" align="left">Phase timeouts</td>
      <td width="662" align="left">Applies independent limits to long-running operations</td>
    </tr>
    <tr>
      <td width="350" align="left">Archive integrity</td>
      <td width="662" align="left">Tests compressed archive contents</td>
    </tr>
    <tr>
      <td width="350" align="left">SHA256 verification</td>
      <td width="662" align="left">Generates and checks an archive checksum</td>
    </tr>
    <tr>
      <td width="350" align="left">Persistent success logs</td>
      <td width="662" align="left">Saves execution and phase logs with successful backups</td>
    </tr>
  </tbody>
</table>


## Requirements

- A running Unraid system.
- Root access to the Unraid terminal.
- A mounted and readable `/boot` device.
- A supported writable storage destination.
- Sufficient free space on the selected destination.
- Standard command-line utilities required by the script, including
  Bash, ZIP, unzip, SHA256 tools, timeout, flock, and mount utilities.
- No conflicting backup or operating system update operation.

The utility performs its own safety preflight before archive creation.

An existing `/boot/unRAIDServer` staging directory causes the utility
to refuse execution. Do not remove that directory merely to bypass
the safety check. Investigate the update state first.

## Quick start

Download the utility from the repository and review its contents.

Transfer the script to your Unraid server using your preferred
trusted file-transfer method.

Open the Unraid terminal as `root`, change to the directory
containing the script, and run:

```bash
bash flash-backup.sh
```

Display help:

```bash
bash flash-backup.sh --help
```

Display the utility version:

```bash
bash flash-backup.sh --version
```

Select a specific supported storage destination:

```bash
bash flash-backup.sh --destination /mnt/disk1/flash-backups
```

The example destination must be adapted to the actual storage
configuration of your server.

SSH is not a requirement of the utility itself. It may be used
externally to transfer or execute the script, but the backup
operation runs locally on the Unraid server.

## Architecture

<img src="images/flash-backup/architecture.svg" width="1012" alt="Unraid Flash Backup Architecture">

## Storage selection

### Automatic mode

The utility evaluates suitable mounted storage locations below
`/mnt`.

Supported destination filesystem types include XFS, Btrfs,
ZFS, and ext4.

The automatic selection prefers the eligible destination with the
largest available free space.

Both array disks and storage pools can be selected.

The utility avoids using the boot device itself as the backup
destination and excludes unsupported mount locations.

The required free space is calculated conservatively:

```text
Required space = 2 x used flash space + 256 MiB
```

The free-space estimate is a safety margin, not a prediction of
the final compressed archive size.

### Manual mode

Use `--destination` or `-d` to specify a supported location.

```bash
bash flash-backup.sh -d /mnt/cache/flash-backups
```

The destination must resolve to an eligible writable mounted
filesystem with sufficient free space.

A manually specified destination is still subject to the utility's
storage safety checks.

### Storage decision flow

<img src="images/flash-backup/storage-selection.svg" width="1012" alt="Backup Storage Selection">

## Backup workflow

The utility performs a safety preflight and destination selection,
followed by five monitored backup phases.

<img src="images/flash-backup/backup-workflow.svg" width="1012" alt="Monitored Backup Workflow">

Existing successful backup directories are preserved.

If a monitored phase fails, the utility reports the error and
attempts to remove the incomplete backup artifacts.

## Monitoring and timeouts

Version 1.1.0 adds independent monitoring and time limits for
all five backup phases.

<table width="100%">
  <thead>
    <tr>
      <th width="350">Phase</th>
      <th width="662">Time limit</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td width="350" align="left">ZIP creation</td>
      <td width="662" align="right">30 minutes</td>
    </tr>
    <tr>
      <td width="350" align="left">ZIP integrity test</td>
      <td width="662" align="right">10 minutes</td>
    </tr>
    <tr>
      <td width="350" align="left">SHA256 generation</td>
      <td width="662" align="right">10 minutes</td>
    </tr>
    <tr>
      <td width="350" align="left">SHA256 verification</td>
      <td width="662" align="right">10 minutes</td>
    </tr>
    <tr>
      <td width="350" align="left">Storage synchronization</td>
      <td width="662" align="right">5 minutes</td>
    </tr>
  </tbody>
</table>


Progress is reported approximately every five seconds.

The ZIP creation phase also reports the number of archive entries
observed in the ZIP command output.

Example progress output:

```text
[RUNNING] ZIP creation | 0s | ZIP entries: 0
[RUNNING] ZIP creation | 5s | ZIP entries: 10
[RUNNING] ZIP creation | 10s | ZIP entries: 16
[PASS] ZIP creation completed
```

An unchanged ZIP entry count does not necessarily indicate a
stalled backup. Large files can take considerable time to process.

The timeout mechanism allows an additional termination grace
period of up to 15 seconds before requesting forced termination.

The phase limits are not an absolute guarantee against indefinite
kernel-level storage or device stalls. A process blocked in
uninterruptible kernel I/O may not terminate immediately.

## Backup directory structure

A successful backup contains a ZIP archive, a SHA256 checksum,
and six execution or phase log files.

Illustrative structure:

```text
/mnt/disk1/flash-backups/
└── example-server-YYYYMMDD-HHMMSS.random/
    ├── example-server-v7.4.0-flash-YYYYMMDD-HHMMSS.zip
    ├── example-server-v7.4.0-flash-YYYYMMDD-HHMMSS.zip.sha256
    └── Execution and phase logs (6 files)
```

The actual destination, hostname, timestamp, Unraid version,
random directory suffix, and log names are determined at runtime.

Backup directories and archive files are created with restrictive
permissions.

The backup is a file-level archive of `/boot`, not a raw USB
device image.

## Archive verification

The utility performs two independent verification operations:

1. ZIP integrity testing using `unzip`.
2. SHA256 checksum generation and verification.

The ZIP test checks whether the compressed archive contents can
be read and decompressed without detected integrity errors.

SHA256 verification checks that the archive matches its generated
checksum.

To verify a downloaded or copied backup on a Linux system, open
a terminal in the directory containing both files and run:

```bash
sha256sum -c example-server-v7.4.0-flash-YYYYMMDD-HHMMSS.zip.sha256
```

Replace the example filename with the actual checksum filename.

An additional ZIP integrity test can be performed with:

```bash
unzip -tq example-server-v7.4.0-flash-YYYYMMDD-HHMMSS.zip
```

These checks do not prove that the archive is bootable or that
every source file was captured at a single consistent point in time.

## Tested compatibility

The following Unraid releases were successfully tested with
the same utility version, 1.1.0.

<table width="100%">
  <thead>
    <tr>
      <th width="350">Unraid release</th>
      <th width="220">Utility</th>
      <th width="221">Systems tested</th>
      <th width="221">Result</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td width="350" align="left">7.1.4</td>
      <td width="220" align="left">1.1.0</td>
      <td width="221" align="right">1</td>
      <td width="221" align="left">PASS</td>
    </tr>
    <tr>
      <td width="350" align="left">7.3.3</td>
      <td width="220" align="left">1.1.0</td>
      <td width="221" align="right">2</td>
      <td width="221" align="left">PASS</td>
    </tr>
    <tr>
      <td width="350" align="left">7.3.4</td>
      <td width="220" align="left">1.1.0</td>
      <td width="221" align="right">3</td>
      <td width="221" align="left">PASS</td>
    </tr>
    <tr>
      <td width="350" align="left">7.4.0</td>
      <td width="220" align="left">1.1.0</td>
      <td width="221" align="right">1</td>
      <td width="221" align="left">PASS</td>
    </tr>
    <tr>
      <td width="350" align="left"><strong>Total</strong></td>
      <td width="220" align="left"><strong>1.1.0</strong></td>
      <td width="221" align="right"><strong>7</strong></td>
      <td width="221" align="left"><strong>7 successful runs</strong></td>
    </tr>
  </tbody>
</table>


The production tests were completed on December 7, 2026.

The test environments included both array disk and storage pool
destinations. At least one successful test was performed on a
system reported to have no Unraid Dark Theme installed.

These are observed test results, not an official Unraid
certification or a guarantee for other releases.

## Production benchmarks

The following anonymized results were measured during seven
successful production backup runs.

The recorded durations include archive creation, ZIP integrity
testing, SHA256 generation and verification, and storage
synchronization.

<table width="100%">
  <thead>
    <tr>
      <th width="350">Test</th>
      <th width="220">Unraid version</th>
      <th width="221">Reported archive size</th>
      <th width="221">Duration</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td width="350" align="left">A</td>
      <td width="220" align="left">7.4.0</td>
      <td width="221" align="right">2.5G</td>
      <td width="221" align="right">1m 38s</td>
    </tr>
    <tr>
      <td width="350" align="left">B</td>
      <td width="220" align="left">7.1.4</td>
      <td width="221" align="right">1.9G</td>
      <td width="221" align="right">2m 05s</td>
    </tr>
    <tr>
      <td width="350" align="left">C</td>
      <td width="220" align="left">7.3.4</td>
      <td width="221" align="right">2.5G</td>
      <td width="221" align="right">3m 14s</td>
    </tr>
    <tr>
      <td width="350" align="left">D</td>
      <td width="220" align="left">7.3.4</td>
      <td width="221" align="right">2.4G</td>
      <td width="221" align="right">3m 25s</td>
    </tr>
    <tr>
      <td width="350" align="left">E</td>
      <td width="220" align="left">7.3.3</td>
      <td width="221" align="right">2.5G</td>
      <td width="221" align="right">4m 05s</td>
    </tr>
    <tr>
      <td width="350" align="left">F</td>
      <td width="220" align="left">7.3.3</td>
      <td width="221" align="right">2.4G</td>
      <td width="221" align="right">7m 01s</td>
    </tr>
    <tr>
      <td width="350" align="left">G</td>
      <td width="220" align="left">7.3.4</td>
      <td width="221" align="right">2.5G</td>
      <td width="221" align="right">8m 21s</td>
    </tr>
  </tbody>
</table>


### Benchmark summary

<table width="100%">
  <thead>
    <tr>
      <th width="350">Metric</th>
      <th width="662">Observed result</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td width="350" align="left">Successful production runs</td>
      <td width="662" align="right">7</td>
    </tr>
    <tr>
      <td width="350" align="left">Tested Unraid versions</td>
      <td width="662" align="right">4</td>
    </tr>
    <tr>
      <td width="350" align="left">Completed monitored phases</td>
      <td width="662" align="right">35 of 35</td>
    </tr>
    <tr>
      <td width="350" align="left">Timeouts during these runs</td>
      <td width="662" align="right">0</td>
    </tr>
    <tr>
      <td width="350" align="left">Fastest measured run</td>
      <td width="662" align="right">1m 38s</td>
    </tr>
    <tr>
      <td width="350" align="left">Slowest measured run</td>
      <td width="662" align="right">8m 21s</td>
    </tr>
    <tr>
      <td width="350" align="left">Mean measured duration</td>
      <td width="662" align="right">Approximately 4m 16s</td>
    </tr>
    <tr>
      <td width="350" align="left">Median measured duration</td>
      <td width="662" align="right">3m 25s</td>
    </tr>
  </tbody>
</table>


Archive sizes are rounded human-readable values reported by
the operating system.

### Duration visualization

Each block represents approximately 30 seconds.

```text
A  7.4.0   ###                 1m 38s
B  7.1.4   ####                2m 05s
C  7.3.4   ######              3m 14s
D  7.3.4   #######             3m 25s
E  7.3.3   ########            4m 05s
F  7.3.3   ##############      7m 01s
G  7.3.4   #################   8m 21s
```

These measurements are observations from different systems,
not controlled comparative hardware benchmarks.

Performance depends on the boot device, USB connection,
destination filesystem, storage performance, system load,
and backup contents.

## Logging and troubleshooting

The utility reports progress and PASS or FAIL results directly
to the terminal.

Successful backups retain six execution and phase log files.

Temporary execution logs are written below `/tmp`. Preserve
relevant failure logs before rebooting because `/tmp` is volatile.

<table width="100%">
  <thead>
    <tr>
      <th width="350">Symptom</th>
      <th width="662">Recommended action</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td width="350" align="left">No eligible destination</td>
      <td width="662" align="left">Check mounted storage and available space</td>
    </tr>
    <tr>
      <td width="350" align="left">Insufficient free space</td>
      <td width="662" align="left">Select another supported destination</td>
    </tr>
    <tr>
      <td width="350" align="left">Update staging detected</td>
      <td width="662" align="left">Investigate the pending update state</td>
    </tr>
    <tr>
      <td width="350" align="left">Backup lock held</td>
      <td width="662" align="left">Check whether another utility instance is running</td>
    </tr>
    <tr>
      <td width="350" align="left">ZIP entry count unchanged</td>
      <td width="662" align="left">Allow the current large file to finish</td>
    </tr>
    <tr>
      <td width="350" align="left">Phase timeout</td>
      <td width="662" align="left">Inspect the relevant phase log and storage health</td>
    </tr>
    <tr>
      <td width="350" align="left">ZIP integrity failure</td>
      <td width="662" align="left">Do not use the incomplete archive</td>
    </tr>
    <tr>
      <td width="350" align="left">SHA256 mismatch</td>
      <td width="662" align="left">Do not trust the archive; investigate storage or transfer errors</td>
    </tr>
    <tr>
      <td width="350" align="left">Log persistence warning</td>
      <td width="662" align="left">Preserve available logs and review the destination</td>
    </tr>
  </tbody>
</table>


A successful standalone backup does not establish the cause of
a native Unraid WebGUI backup or operating system update failure.

## Security and privacy

Flash backups can contain highly sensitive information, including:

- Unraid license information.
- SSH private keys.
- Network configuration.
- User and service configuration.
- Plugin settings.
- Credentials or authentication material.

ZIP archives created by this utility are not encrypted.

Store them in a protected location and use appropriate encryption
for independent external backup copies.

A top-level `flash-backups` directory on an array disk or pool
may be exposed as an Unraid user share.

Review the corresponding SMB and NFS export settings before
making backup files available over the network.

The utility does not configure share exports or network access.

Do not upload real backup archives, private configuration files,
hostnames, internal addresses, or unredacted execution logs to
public issue trackers or repositories.

SHA256 checksums detect archive changes but do not provide
encryption or independent proof of authenticity.

## Recovery considerations

After a successful backup:

1. Copy the ZIP archive and its SHA256 file to an independent,
   protected storage location.
2. Verify the copied archive against the checksum.
3. Preserve the archive and checksum together.
4. Consult the official Unraid recovery and USB replacement
   instructions when restoration is required.

The utility does not prepare a replacement USB device, transfer
a license, or automatically restore a boot device.

Do not overwrite a working boot device merely to test recovery.

A replacement USB device may require boot preparation and
license transfer according to the official Unraid procedures.

Official documentation: https://docs.unraid.net/

## Limitations

- This utility creates a file-level backup, not a raw disk image.
- A live backup is not an atomic filesystem snapshot.
- ZIP and SHA256 verification do not prove bootability.
- A complete boot-device restoration test has not yet been
  performed as part of the documented test series.
- Other Unraid releases and storage configurations may behave
  differently from the tested environments.
- Timeout handling cannot guarantee termination of processes
  blocked in uninterruptible kernel I/O.
- Failure cleanup and log persistence depend on the operating
  system and destination remaining responsive.
- External backup copies must be created and verified separately.
- Array data, virtual machine disks, and Docker application data
  outside `/boot` are not included.
- The utility does not repair native Unraid backup or update
  functionality.

---

**Project:** topa-LE/unraid-dark-theme\
**Component:** Standalone Flash Backup Utility\
**Version:** 1.1.0
