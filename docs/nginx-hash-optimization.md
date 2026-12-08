# Nginx Hash Optimization Utility

[Back to Unraid Dark Theme](../README.md)

A standalone utility for resolving the Nginx `variables_hash`
configuration warning observed on Unraid. The optional boot helper
automatically reapplies the optimization after a system restart.

The Unraid Dark Theme is not required.

## Overview

<table width="100%">
<tr>
<th width="350" align="left">Component</th>
<th width="662" align="left">Description</th>
</tr>
<tr>
<td><a href="../scripts/nginx-hash-optimize.sh">Optimization Utility</a></td>
<td>Version 1.0.3 — detection, validation, activation and rollback.</td>
</tr>
<tr>
<td><a href="../scripts/nginx-hash-boot.sh">Boot Helper</a></td>
<td>Version 1.0.0 — verified, non-blocking startup integration.</td>
</tr>
<tr>
<td>Optimization</td>
<td><code>variables_hash_max_size 2048;</code></td>
</tr>
<tr>
<td>Active configuration</td>
<td><code>/etc/nginx/nginx.conf</code></td>
</tr>
<tr>
<td>Persistent storage</td>
<td><code>/boot/config/custom/nginx-hash-optimize/</code></td>
</tr>
<tr>
<td>Validated environment</td>
<td>Unraid 7.4.1, Nginx 1.30.7.</td>
</tr>
</table>

The utility detects the specific warning before making changes.
It refuses to override existing explicit hash directives when
the target warning remains present.

The vendor template is not modified. No optimization is performed
when the target warning is absent.

## Architecture

<img src="images/nginx-hash-optimization/architecture.svg" width="1012" alt="Nginx Hash Optimization Architecture">

## Manual operation

Run as root on Unraid with the boot device mounted and Nginx
available. Obtain both scripts from the same verified repository
revision before installing them.

The following commands assume the utility has been copied to
the current working directory.

Check the configuration without activating changes:

```bash
bash nginx-hash-optimize.sh --check
```

Apply the optimization if required:

```bash
bash nginx-hash-optimize.sh --apply
```

Restore the saved configuration for the current boot:

```bash
bash nginx-hash-optimize.sh --rollback
```

The utility validates the candidate configuration before activation,
preserves file ownership and permissions, performs a graceful
Nginx reload and checks the WebGUI HTTP response.

If activation fails, automatic recovery is attempted. Recovery
records are retained when restoration cannot be verified.

## Optional startup integration

The boot helper waits for Nginx and the local WebGUI to become
available before running the verified optimization utility.

Run the following commands as root on Unraid, from a directory
containing both release scripts.

The source files are verified before installation. This procedure
is intended for new installations only and refuses to overwrite
existing release files. For an existing installation, preserve
the installed scripts and recovery state before performing a
controlled replacement.

```bash
(
    set -euo pipefail
    umask 077

    BASE="/boot/config/custom/nginx-hash-optimize"

    [[ "$(id -u)" == 0 ]]
    [[ -s /etc/unraid-version ]]
    mountpoint -q /boot

    printf '%s\n' \
      '10d90a69c585fdfb52aadc0bd8155d21f14957a9dfcbdee8bc4eea4ba77d2686  nginx-hash-optimize.sh' \
      'f5cf302626952e873902442272e04a7e3126c999292332d35c0e2214a1296781  nginx-hash-boot.sh' \
      | sha256sum -c -

    [[ ! -L "$BASE" ]]
    mkdir -p "$BASE"

    for FILE in nginx-hash-optimize.sh nginx-hash-boot.sh utility.sha256; do
        if [[ -e "$BASE/$FILE" || -L "$BASE/$FILE" ]]; then
            echo "[FAIL] Existing installation: $BASE/$FILE"
            exit 1
        fi
    done

    cp nginx-hash-optimize.sh nginx-hash-boot.sh "$BASE/"

    printf '%s\n' \
      '10d90a69c585fdfb52aadc0bd8155d21f14957a9dfcbdee8bc4eea4ba77d2686  nginx-hash-optimize.sh' \
      > "$BASE/utility.sha256"

    (
        cd "$BASE"
        sha256sum -c utility.sha256

        printf '%s\n' \
          'f5cf302626952e873902442272e04a7e3126c999292332d35c0e2214a1296781  nginx-hash-boot.sh' \
          | sha256sum -c -
    )

    sync
    echo "[PASS] Release installed and verified"
)
```

If installation is interrupted, inspect the destination before
retrying. Do not remove existing boot-specific recovery records.

Test the installed helper manually:

```bash
bash /boot/config/custom/nginx-hash-optimize/nginx-hash-boot.sh --run
```

Back up `/boot/config/go` before editing it. Review existing
startup commands, control flow and line endings.

Add the following block once, at a reachable position after the
existing management utility and theme startup commands:

```bash
# BEGIN TOPA-LE NGINX HASH OPTIMIZATION
# Independent, non-blocking startup integration.
(
    /bin/bash /boot/config/custom/nginx-hash-optimize/nginx-hash-boot.sh --run
) </dev/null >>/var/log/nginx-hash-boot-startup.log 2>&1 &
# END TOPA-LE NGINX HASH OPTIMIZATION
```

Validate the edited startup file with `bash -n /boot/config/go`.
Do not execute the complete startup file manually.

Perform a controlled reboot and verify the startup log,
Nginx configuration and normal server operation.

## Optimization workflow

<img src="images/nginx-hash-optimization/workflow.svg" width="1012" alt="Safe Nginx Optimization Workflow">

## Production validation

<table width="100%">
<tr>
<th width="350" align="left">Verification</th>
<th width="662" align="left">Result</th>
</tr>
<tr>
<td>Manual apply, rollback and reapply</td>
<td>PASS</td>
</tr>
<tr>
<td>Automatic optimization after reboot</td>
<td>PASS — original warning detected and resolved.</td>
</tr>
<tr>
<td>Post-boot verification</td>
<td>17 PASS / 0 FAIL / 0 WARN</td>
</tr>
<tr>
<td>WebGUI availability</td>
<td>3 of 3 HTTP probes returned 302.</td>
</tr>
<tr>
<td>Storage and Docker</td>
<td>All seven data disks mounted; Docker daemon reachable.</td>
</tr>
<tr>
<td>Configuration integrity</td>
<td>Vendor template and protected release files unchanged.</td>
</tr>
</table>

Validated on a production Unraid 7.4.1 system on 8 December 2026.

## Logs and recovery

- Startup log: `/var/log/nginx-hash-boot-startup.log`
- Helper logs: `/tmp/nginx-hash-boot-*`
- Utility logs: `/tmp/nginx-hash-optimize-*`
- Persistent recovery: `/boot/config/custom/nginx-hash-optimize/<boot-id>/`

Runtime logs are volatile. Preserve them on persistent storage
before restarting when troubleshooting.

To disable automatic execution, back up the startup file and
remove only the marked optimization block from `/boot/config/go`.
Use the utility's rollback command to restore the current boot's
saved configuration, if available.

If automatic recovery fails, retain the recovery directory and
review the logs before attempting further changes.

## Limitations

- Tested on Unraid 7.4.1 with Nginx 1.30.7; other versions are not
  yet covered by production validation.
- The boot helper does not continuously monitor Nginx or reapply
  changes after later configuration regeneration.
- The optimization resolves a configuration warning. No performance
  improvement has been measured.
- HTTP response verification is not a complete application-level
  WebGUI test.
- The utility does not install its own startup hook or download
  updates automatically.

---

[Back to Unraid Dark Theme](../README.md)
