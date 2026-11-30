# power-daemon-brightness-keys

power_daemon watches /dev/power/acpi_video/* (from acpi-video-brightness/)
and steps the main screen brightness by 5% with BScreen::SetBrightness().
Never below 5%.

Apply after acpi-video-brightness. power-daemon-scheduler and
power-preferences are stacked on top of this patch (same constructor
lines in power_daemon.cpp).

Jam target: power_daemon. Restart it with launch_roster.
