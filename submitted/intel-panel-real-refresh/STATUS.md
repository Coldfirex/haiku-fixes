
2026-12-28: rebased head e3740199f1 run on the XPS 15 9560 with the haiku packages of the PR's own CI image
(hrev60072+4850; app_server 302656197d, intel_extreme.accelerant c4e93436df, both seen loaded). 81 modes, all 60 Hz.
Workspace switches between equal saved modes: 0 mode sets, also after a display suspend and resume
(AS_SET_DISPLAY_SUSPENDED, as power_daemon sends for the lid) and after `systemsleep -t 20`. 100 switches with 10
display suspends: 60 mode sets, as expected (50 to or from the workspace with other timings, 10 resumes), same
app_server, no log errors. Stock restored. Lid not closed by hand, panel not watched. CI green on all three.
