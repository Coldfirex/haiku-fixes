ProcessController: stop saving and restoring the scheduler mode.

The saved mode was put back at every login and overrode power_daemon
(power-daemon-scheduler) and the LidMonitor. The "Power saving" menu
item still switches the mode for the running session; it is just no
longer remembered.

Independent of the other power patches.
