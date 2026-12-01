# Road to Beta 1

The checks the Cosmo's Beta 1 testers went through
([cosmo docs/beta-testing.md](https://github.com/atzandrew/cosmo-linux618/blob/main/docs/beta-testing.md)),
adapted to the Astro. Ticked = works on the Astro today (2026-11-29).

**Start and setup**
- [ ] Setup opens on the first start and creates your account
- [x] After the restart, the login screen appears and your password works

**Screen and input**
- [x] The picture is right: no flicker, no wrong colours
- [x] Touch works across the whole screen
- [x] Every key on the keyboard types the right character, Fn layer included
- [ ] Esc on a short press of the power key, power menu on a long press
      (Esc works)
- [x] The keyboard backlight turns on (on/off only today)
- [ ] Opening and closing the slide is seen
- [x] The volume keys on the keyboard work
- [ ] The side volume buttons work

**Network**
- [x] Wi-Fi connects, and Firefox opens a web page
- [x] Wi-Fi reconnects by itself after a restart
- [ ] Wi-Fi reconnects by itself after sleep
- [x] Bluetooth finds and pairs a device
- [ ] Bluetooth headphones or a speaker play sound
- [ ] A paired Bluetooth device reconnects by itself after sleep

**Sound and video**
- [x] The speaker plays sound
- [ ] Headphones play sound
- [ ] A YouTube video plays smoothly in Firefox (Firefox's media sandbox
      blocks hardware decode; smooth 1080p60 so far only with the sandbox
      off, which is a test setup, not shipped)

**Sleep and battery**
- [ ] Closing the slide or the power key puts the Astro to sleep, and it
      wakes again
- [ ] After a night asleep the battery has dropped by only a few percent
- [ ] A wall charger charges it (charging from a computer works)

**Ports and cards**
- [ ] A USB stick or mouse works in the left port
- [ ] A USB stick or mouse works in the right port
- [ ] A microSD card shows up in the file manager

**Apps** (not in the Astro image yet, except Firefox)
- [ ] Firefox, Thunderbird and LibreOffice open
- [ ] Discover installs an app from Flathub
- [ ] A game (KPatience, KSudoku or KBlocks) runs

**Off and on**
- [x] Shut down from the menu switches the Astro off
- [x] Restart from the menu comes back to the login screen
