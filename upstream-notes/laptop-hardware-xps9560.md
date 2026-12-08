# Laptop (.130) hardware support: Dell XPS 15 9560 (checked 2026-12-08, all7 2027-18 on main a44e58706)

i7-7700HQ, HD 630 + GTX 1050 Mobile, Intel AX210 Wi-Fi/BT (replacement card), SK hynix PC300 NVMe.

## Working
Wi-Fi (iaxwifi200), Intel display (intel_extreme, 2560x1600), HDA audio, keyboard, I2C touchpad,
Elan USB touchscreen (04f3:24a1), NVMe, USB storage, battery/AC/lid/buttons, brightness keys
(acpi_video: a non-packaged build from 2026-12-05, not in main; keep it), intel_pstates, C-states.

## Not working (no driver), ranked by effort
1. Stale non-packaged intel_extreme.accelerant (2026-11-27), "Could not resolve symbol 'edid_dump'": DELETED 2026-12-08.
2. SMBus 8086:a123: i801 lists only 9d23; adding a123 gives nothing here (no InterTouch pad). User: skip.
3. Webcam Microdia 0c45:6713 (UVC 1.0, YUY2 + MJPEG, iso alternates up to 3x1024): main's usb_webcam
   has not built UVC since 2011. WORKS with atomozero's PRs 990+991+1052 (add-on built from pr-1052,
   in ~/config/non-packaged/add-ons/media; kernel without #986): CodyCam shows the picture, no xHCI
   errors while streaming. User posted a test report on PR 990 (2026-12-08). Remove the non-packaged
   add-on once those PRs are in the installed system.
4. CPU temperature readout: no coretemp-style driver (MSR IA32_THERM_STATUS); ~1 day.
5. Bluetooth AX210 8087:0032: h2intel.cpp loads firmware only for 8260 (0a2b); AX200/AX210 use the TLV
   boot flow (FreeBSD iwmbtfw as BSD reference); ~2-4 days. usb_audio also probes 8087:0032 at boot.
6. Dell WMI hotkeys: no Dell WMI driver (WMIAsus.cpp as model); low value.
7. Dell fan/SMM: no driver; clean-room needed (Linux dell-smm is GPL); SMM calls can hang some models.
8. SD reader Realtek RTS525A 10ec:525a: port FreeBSD rtsx onto the mmc bus; 1-2 weeks.
9. xHCI boot-time errors (slot 5 ep 3 stall, TRB not found x5, command 13 Parameter): before any streaming; device unknown.
10. MEI 8086:a13a, PMC 8086:a121, thermal 8086:1903: nothing user-facing.
11. Suspend (S3): no support in RenkuOS; months.
12. NVIDIA GTX 1050 (10de:1c8d): impractical; Intel drives the panel.

Boot-log noise, harmless: DP AUX "_DpAuxTransfer: IO Error" x8 on DDI A (EDID still read); ps2_dev reset
timeout (no PS/2 aux device); ahci finds the controller in RAID mode with no SATA disk.
