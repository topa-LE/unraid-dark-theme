# Theme Integrity & Update Utility

**Version:** 1.1.0\
**Platform:** Unraid OS\
**License:** See the repository license.

The Theme Integrity & Update Utility provides controlled,
commit-specific verification and synchronization of an existing
topa-LE Unraid Dark Theme installation.

It operates independently of the Unraid operating system update
mechanism and the existing theme installer.

## Features

- Export managed theme files from a specific Git commit.
- Generate SHA256 checksums and a managed-file inventory.
- Calculate and verify an independently pinned release fingerprint.
- Detect missing, modified, invalid, and unexpected theme assets.
- Verify existing runtime integration markers.
- Synchronize an existing theme installation.
- Preserve unmanaged local files and theme state.
- Create verified recovery copies before activation.
- Support explicit rollback and automatic recovery attempts.
- Prevent concurrent utility operations through locking.
- Record the installed commit and release fingerprint.
- Support offline development and testing.

## Architecture

![Theme Integrity Architecture](images/theme-integrity/architecture.svg)

Release preparation takes place on a trusted build workstation.
The exported release and verified utility are transferred to the
Unraid host through a trusted administrative connection.

The utility does not automatically download a moving Git branch.

The managed installation is located at:

    /boot/config/custom-css/topa-LE/

The validated reference release contains 69 managed files.

| Component | Files |
| --- | ---: |
| CSS stylesheets | 12 |
| JavaScript modules | 6 |
| Fonts and font licenses | 43 |
| Theme scripts and script library | 5 |
| Login stylesheet and image | 2 |
| VERSION | 1 |
| Total | 69 |

Future releases may contain a different number of managed files.

## Requirements

### Build workstation

- Bash, Git, and standard GNU utilities.
- A trusted local repository.
- An explicitly approved full Git commit identifier.
- Sufficient storage for exported releases.

### Unraid host

- An existing compatible theme installation.
- Root privileges for production operations.
- A mounted and writable USB boot filesystem.
- Bash and required system utilities.
- Sufficient free space for multiple recovery copies.
- A trusted utility and independently verified release.

Before synchronization, confirm that no operating system update,
legacy installer, or other theme maintenance operation is active.

Create an independent verified backup outside the USB filesystem.

## Command reference

Utility path: `scripts/theme-integrity.sh`

| Command | Purpose |
| --- | --- |
| `--help` | Display usage information |
| `--version` | Display utility version |
| `--export REPOSITORY COMMIT DESTINATION` | Export a release |
| `--fingerprint RELEASE_DIRECTORY` | Verify and fingerprint a release |
| `--check RELEASE_DIRECTORY` | Verify installed managed files |
| `--runtime` | Verify runtime integration markers |
| `--status` | Display recorded release metadata |
| `--sync RELEASE_DIRECTORY FINGERPRINT` | Synchronize an installation |
| `--rollback RECOVERY_DIRECTORY` | Restore a previous installation |
| `--check-tree RELEASE_DIRECTORY TARGET` | Inspect an offline tree |
| `--sync-tree RELEASE_DIRECTORY TARGET FINGERPRINT` | Synchronize an offline tree |
| `--rollback-tree TARGET RECOVERY_DIRECTORY` | Restore an offline tree |

Offline synchronization and rollback are intended for non-root
development and testing.

## Export a release

On the trusted build workstation:

    REPOSITORY="$HOME/github_repos/unraid-dark-theme"
    COMMIT="$(git -C "$REPOSITORY" rev-parse HEAD)"
    RELEASE="$HOME/theme-release-$COMMIT"

Review and approve the selected commit before exporting it.

    bash "$REPOSITORY/scripts/theme-integrity.sh" \
        --export "$REPOSITORY" "$COMMIT" "$RELEASE"

The destination must not already exist.

The export reads committed Git objects rather than uncommitted
working-tree modifications.

The exported release contains:

    release/
    |-- COMMIT
    |-- managed-files.txt
    |-- release.sha256
    `-- files/

Calculate the release fingerprint:

    bash "$REPOSITORY/scripts/theme-integrity.sh" \
        --fingerprint "$RELEASE"

Record the fingerprint independently and transfer the release
and utility through a trusted connection.

The fingerprint binds the release metadata and checksum manifest.
It is not a digital signature and does not establish publisher
identity by itself.

Verify the utility checksum against a trusted reference before
executing it with root privileges.

## Verify an existing installation

The following examples assume that the utility and release have
already been transferred to the intended Unraid host.

Adjust the example paths to the actual transferred files.

    UTILITY="/tmp/theme-integrity.sh"
    RELEASE="/tmp/theme-release"

    bash "$UTILITY" --check "$RELEASE"
    bash "$UTILITY" --runtime
    bash "$UTILITY" --status

The integrity check reports matching, missing, invalid, modified,
and unexpected managed assets.

Unexpected assets are reported rather than silently deleted.
Investigate references and create a verified backup before
quarantining an additional file.

The status command displays recorded metadata. It does not replace
a fresh integrity check.

## Runtime integration

The runtime check verifies 15 expected integration markers:

- Main web interface CSS loader.
- Six JavaScript modules.
- Boot page stylesheet.
- Login stylesheet and avatar.
- Login footer link.
- Persistent theme startup hook.
- WebTerminal theme marker.
- Dynamix terminal and theme settings.

Marker verification does not prove complete PHP or JavaScript
execution, browser rendering, or application functionality.

Perform a browser refresh and visual inspection after synchronization.

## Synchronize an installation

![Synchronization Workflow](images/theme-integrity/workflow.svg)

Create an independent verified backup before proceeding.

Use the release fingerprint obtained from the trusted build
workstation, not a fingerprint accepted solely from an untrusted
transferred release.

    UTILITY="/tmp/theme-integrity.sh"
    RELEASE="/tmp/theme-release"
    FINGERPRINT="REPLACE_WITH_APPROVED_RELEASE_FINGERPRINT"

    bash "$UTILITY" --sync "$RELEASE" "$FINGERPRINT"

The synchronization workflow:

1. Verify the release and expected fingerprint.
2. Create and verify a backup of the existing installation.
3. Prepare a candidate tree containing the managed release files.
4. Preserve local state and unmanaged files.
5. Validate the candidate before activation.
6. Replace the active installation.
7. Verify the installed files and record release metadata.

The utility reports the recovery directory.

Do not remove recovery data while rollback may still be required.

Synchronization does not install a missing theme from scratch,
repair missing runtime hooks, or perform an Unraid OS update.

## Installed release metadata

Successful synchronization records metadata under:

    /boot/config/custom-css/topa-LE/.theme-integrity/

The directory contains:

    COMMIT
    FINGERPRINT
    managed-files.txt
    release.sha256

These files record the selected release. They are not independent
proof that the current installation remains unchanged.

## Backup and rollback

Recovery directories are created alongside the theme installation:

    /boot/config/custom-css/.topa-LE.recovery.XXXXXXXX/

The exact directory is printed by the utility.

To restore the previous installation:

    UTILITY="/tmp/theme-integrity.sh"
    RECOVERY="/boot/config/custom-css/.topa-LE.recovery.XXXXXXXX"

    bash "$UTILITY" --rollback "$RECOVERY"

Replace the example path with the actual recovery directory.

Rollback validates the recovery data and checks the active
installation against the recorded post-synchronization state.

Subsequent modifications can cause rollback to be rejected.
Do not bypass this protection without investigating the differences.

After rollback, verify the restored installation against its
appropriate reference release and inspect runtime integration.

Recovery directories are retained and consume USB storage.
Keep independently verified copies of important recovery data.

## Automatic recovery

Controlled local tests verified recovery from:

- Failed candidate activation.
- Detected corruption after candidate activation.
- Failed rollback activation.

A concurrent-operation test verified rejection without changes.

Automatic recovery is attempted for detected failures. These tests
do not establish recovery from arbitrary process termination,
filesystem corruption, or sudden power loss.

## Safety and limitations

- An existing compatible theme installation is required.
- The utility does not update Unraid OS.
- Missing runtime integration is not automatically repaired.
- Unexpected assets are not automatically deleted.
- Release fingerprints are not publisher signatures.
- Directory replacement uses multiple rename operations.
- The complete replacement is not an atomic transaction.
- Theme assets may be briefly unavailable during activation.
- Power-loss and forced-termination recovery are not validated.
- An independent backup outside the USB stick is recommended.
- Legacy installers and OS updates must not run concurrently.
- Recovery copies consume additional USB storage.
- Temporary files under `/tmp` are lost after reboot.
- Keep a trusted utility copy available for later recovery.
- Runtime markers do not prove complete browser functionality.

If automatic recovery cannot be confirmed, preserve all recovery
data. Do not start another synchronization or reboot until the
installation state has been assessed.

The production validation used identical managed theme assets
before and after synchronization. Migration between different theme
releases has not yet been validated on a production Unraid host.

## Validation results

Validation was completed on December 8, 2026.

### Local development tests

| Test group | Result |
| --- | ---: |
| Initial integrity tests | 13/13 |
| Synchronization and rollback tests | 18/18 |
| Recovery and concurrency tests | 4/4 |
| Total | 35/35 |

### Production validation

Reference platform: Unraid OS 7.4.1.

| Validation | Result |
| --- | ---: |
| Managed theme files | 69/69 |
| Runtime integration markers | 15/15 |
| Production synchronizations | 2/2 |
| Production rollback | 1/1 |
| Visual browser checks | 5/5 |

The initial production assessment detected one unexpected CSS file.
The file was independently backed up, verified, and quarantined.

The production test confirmed restoration of the original file
contents and inventory, followed by successful synchronization
and release metadata registration.

The protected boot startup and Nginx configuration files remained
unchanged.

These results apply to the tested reference release and environment.
They do not guarantee compatibility with every future release.

## Troubleshooting

| Symptom | Recommended action |
| --- | --- |
| Fingerprint mismatch | Reject the release and verify its trusted source |
| Missing or modified files | Review the integrity report |
| Unexpected asset | Investigate references and back up the asset |
| Missing runtime marker | Investigate existing theme integration |
| Commit metadata absent | Verify files against the reference release |
| Concurrent operation rejected | Wait for active maintenance to finish |
| Rollback rejected | Inspect recovery integrity and subsequent changes |
| Recovery not confirmed | Preserve recovery data and assess installation |

Never remove recovery data solely to bypass an error.

## Related utilities

- [Flash Backup Utility](flash-backup.md)
- [Nginx Hash Optimization Utility](nginx-hash-optimization.md)

[Back to the project README](../README.md)
