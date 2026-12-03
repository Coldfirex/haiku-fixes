# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: acpi_thermal: fall back to the ACPI name when _STR is missing

Target: RenkuOS/Source `main`. One commit, `acpi_thermal.c` only.

B_GET_DEVICE_NAME only tried _STR. _STR is optional, and most
firmware leaves it out of thermal zones. Every call then failed with
B_ERROR and logged "could not get zone name: General system error",
which ActivityMonitor triggers each time it starts.

Return the zone's ACPI name (e.g. "THM" for `\_TZ_.THM_`) when _STR is
missing or unusable, without logging.

Also fix the _STR path: the name was copied with a size equal to its
length, so the last character was dropped. A _STR that returned no
object or an unexpected type was not handled.

## How this was tested

Dell XPS 15 9560, RenkuOS hrev60072+1418. Its thermal zone `\_TZ_.THM_` has
only `_CRT` and `_TMP`. A small tester calls B_GET_DEVICE_NAME the way
ActivityMonitor does:

| | Unpatched | Patched |
|---|---|---|
| Name (256-byte buffer) | B_ERROR | "THM" |
| Name (4-byte buffer) | B_ERROR | "THM" |
| Log | "could not get zone name: General system error" | nothing |
| Temperatures | 107.0 / 25.0 °C | unchanged |

The final build ran for a day with nothing logged. The name trimming was
also checked against other path shapes (`TZ00`, `TZ0_`, a root-level
`\THRM`). Not tested: the _STR path itself, since no firmware here has it.
