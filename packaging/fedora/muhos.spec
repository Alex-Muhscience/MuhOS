# MuhOS: Fedora package. Every bundled asset is listed with its license in ASSETS.md;
# %check fails the build if any is not cleared for redistribution.

%global upstream_version 2.2.13

Name:           muhos
Version:        0.1.5
Release:        1%{?dist}
Summary:        Desktop shell for Hyprland on Fedora, based on Serpantinum

# Code, MuhOS sounds and images: AGPL-3.0-or-later.
# Fonts: src/assets/fonts/LICENSES. Sounds: src/assets/sounds/SOURCES.md. Full list: ASSETS.md.
License:        AGPL-3.0-or-later AND OFL-1.1 AND MIT AND Apache-2.0 AND Bitstream-Vera AND CC-BY-3.0 AND CC-BY-4.0 AND CC0-1.0 AND Unlicense AND WTFPL
URL:            https://github.com/Alex-Muhscience/MuhOS
Source0:        %{name}-%{version}.tar.gz

BuildRequires:  systemd-rpm-macros
BuildRequires:  python3
BuildRequires:  bash
BuildRequires:  desktop-file-utils

# The bundled titlebars.so is built without -g; without this rpm fails
# on the empty debugsource file list.
%global debug_package %{nil}

# Versions the upstream base release was tested with (its Nix pin).
# Fedora 44 and 45 ship older Quickshell/Matugen and no Hyprland; Quickshell
# and Matugen are packaged by MuhOS, Hyprland comes from a COPR.
Requires:       quickshell >= 0.3.2
Requires:       matugen >= 4
Requires:       hyprland >= 0.56
# The title-bar plugin is an ELF binary, so it lives in its own arch
# subpackage; the rest of muhos stays noarch.
Requires:       %{name}-titlebars%{?_isa} = %{version}-%{release}
# Hyprland's own dialogs (app-not-responding, permission prompts); Hyprland
# warns at login when it is missing. Same COPR as Hyprland.
Requires:       hyprland-guiutils

Requires:       qt6-qtdeclarative
Requires:       qt6-qtwayland
Requires:       qt6-qtmultimedia
Requires:       qt6-qt5compat
Requires:       qt6-qtwebsockets
Requires:       qt6-qtsvg
Requires:       python3
Requires:       python3-websockets
Requires:       python3-jeepney
Requires:       bash
Requires:       bc
Requires:       coreutils
Requires:       file
Requires:       findutils
Requires:       fontconfig
Requires:       jq
Requires:       procps-ng
Requires:       psmisc
Requires:       socat
Requires:       util-linux
Requires:       inotify-tools
Requires:       xdg-user-dirs
Requires:       wl-clipboard
Requires:       cliphist
Requires:       grim
Requires:       slurp
Requires:       playerctl
Requires:       brightnessctl
Requires:       pamixer
Requires:       pipewire-utils
Requires:       wireplumber
Requires:       /usr/bin/notify-send
# Apps are opened with gtk-launch, each in its own systemd scope.
Requires:       /usr/bin/gtk-launch
Requires:       NetworkManager
Requires:       bluez
Requires:       lm_sensors
Requires:       ImageMagick
Requires:       (ffmpeg-free or ffmpeg)
Requires:       systemd
# Default interface font and app icon theme (see muhos-session, muhos-shell).
Requires:       adwaita-sans-fonts
Requires:       adwaita-icon-theme
# macOS look for apps in the MuhOS session (packaging/fedora/dconf): WhiteSur
# GTK theme and icons (MuhOS packages, packaging/fedora/whitesur) and Inter as
# the app font. Applied through a MuhOS-only dconf profile.
Requires:       whitesur-gtk-theme
Requires:       whitesur-icon-theme
Requires:       rsms-inter-fonts
Requires:       dconf

# Features degrade without these; the split is provisional until VM testing.
Recommends:     xdg-desktop-portal-hyprland
Recommends:     xdg-desktop-portal-gtk
Recommends:     adwaita-icon-theme
Recommends:     adw-gtk3-theme
Recommends:     qt6ct
Recommends:     kitty
Recommends:     nautilus
Recommends:     pavucontrol
Recommends:     power-profiles-daemon
Recommends:     wf-recorder
Recommends:     zbar
Recommends:     ddcutil
Recommends:     acpi
Recommends:     iw
Recommends:     fd-find
Recommends:     ripgrep
Recommends:     wmctrl
Recommends:     cava
Recommends:     fastfetch
# The equaliser's "dynamics" (compressor and limiter, LADSPA); the EQ itself
# needs only PipeWire.
Recommends:     ladspa-swh-plugins
# Not in Fedora; optional features (screenshot editor, recorder, night light).
Suggests:       satty
Suggests:       gpu-screen-recorder
Suggests:       wl-gammarelay-rs

%description
MuhOS is a Fedora-focused desktop shell for the Hyprland compositor, built on
Quickshell. It is a modified version of Serpantinum %{upstream_version} by
Illia Miroshnichenko. MuhOS adds a login session entry, runs the shell as a
systemd user service, and never modifies existing compositor configuration.

%package titlebars
Summary: Hyprland title-bar plugin for MuhOS
Requires:       hyprland >= 0.56
License:        AGPL-3.0-or-later

%description titlebars
The hyprbars plugin (omarchy-hyprland-titlebars) that draws a title bar with
close, minimise and zoom buttons on windows that request server-side
decorations. Built for the Hyprland version in Requires: above; see
packaging/fedora/hypr/titlebars/README.md for rebuilding it.

%prep
%autosetup

%build
# Nothing to build: QML, shell and Python are installed as-is.

%install
share=%{buildroot}%{_datadir}/%{name}
install -d "$share"
cp -a bin src version.txt "$share/"
# Executable bits: only on scripts, whatever the tarball says.
find "$share" -type f -exec chmod 0644 {} +
find "$share/src" -type f \( -name '*.sh' -o -name '*.py' \) -exec chmod 0755 {} +
chmod 0755 "$share"/bin/*
# Asset licenses are installed once, via %%license.
rm -r "$share/src/assets/fonts/LICENSES" "$share/src/assets/sounds/LICENSES"
# Disables upstream's GitHub update check; updates come from the package.
printf 'rpm\n' > "$share/package-managed"
# The shell shows this as its version (upstream's is in NOTICE).
printf '%s\n' %{version} > "$share/version.txt"
# MuhOS names in the UI and command help; upstream's files stay untouched in
# the source, see tools/brand-languages.
python3 -I tools/brand-languages "$share/src/assets/languages"

# Hyprland defaults: upstream config with the MuhOS autostart.
install -d "$share/hypr"
cp -a compositors/hyprland/. "$share/hypr/"
install -m 0644 packaging/fedora/hypr/autostart.lua "$share/hypr/config/autostart.lua"
install -m 0644 packaging/fedora/hypr/variables.lua "$share/hypr/config/variables.lua"
install -m 0644 packaging/fedora/hypr/muhos.lua "$share/hypr/config/muhos.lua"
echo 'require("config/muhos")' >> "$share/hypr/hyprland.lua"
# hyprbars plugin (title bars for apps without CSD); see
# packaging/fedora/hypr/titlebars/README.md — must be rebuilt for the
# Hyprland version in Requires: above.
install -Dm 0755 packaging/fedora/hypr/titlebars/titlebars.so "%{buildroot}%{_libdir}/%{name}/titlebars.so"
install -Dm 0644 packaging/fedora/hypr/hyprland.lua "$share/skel/hyprland.lua"
install -Dm 0644 config/serpantinum/settings.json "$share/defaults/settings.json"

# Upstream command names, used internally by the shell and keybinds.
install -d %{buildroot}%{_libexecdir}/%{name}
ln -s ../../share/%{name}/bin/serpantinum  %{buildroot}%{_libexecdir}/%{name}/serpantinum
ln -s ../../share/%{name}/bin/serpantinumd %{buildroot}%{_libexecdir}/%{name}/serpantinumd
install -m 0755 packaging/fedora/muhos-shell %{buildroot}%{_libexecdir}/%{name}/muhos-shell
install -m 0755 packaging/fedora/muhos-terminal %{buildroot}%{_libexecdir}/%{name}/muhos-terminal
# The website's installer, run by muhos-update.
install -m 0755 site/install.sh %{buildroot}%{_libexecdir}/%{name}/muhos-install

# Public MuhOS commands.
install -d %{buildroot}%{_bindir}
ln -s ../share/%{name}/bin/serpantinum  %{buildroot}%{_bindir}/muhos
ln -s ../share/%{name}/bin/serpantinumd %{buildroot}%{_bindir}/muhosd
install -m 0755 packaging/fedora/muhos-session %{buildroot}%{_bindir}/muhos-session
install -m 0755 packaging/fedora/muhos-update %{buildroot}%{_bindir}/muhos-update

install -Dm 0644 packaging/fedora/muhos.desktop %{buildroot}%{_datadir}/wayland-sessions/muhos.desktop
install -Dm 0644 packaging/fedora/muhos-settings.desktop %{buildroot}%{_datadir}/applications/muhos-settings.desktop
install -Dm 0644 packaging/fedora/muhos-sound.desktop %{buildroot}%{_datadir}/applications/muhos-sound.desktop
install -Dm 0644 packaging/fedora/icons/muhos-sound.svg %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/muhos-sound.svg
install -Dm 0644 packaging/fedora/muhos-apps.desktop %{buildroot}%{_datadir}/applications/muhos-apps.desktop
install -Dm 0644 packaging/fedora/icons/muhos-apps.svg %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/muhos-apps.svg
install -Dm 0644 packaging/fedora/muhos-shell.service %{buildroot}%{_userunitdir}/muhos-shell.service
install -Dm 0644 packaging/fedora/muhos-session.target %{buildroot}%{_userunitdir}/muhos-session.target
install -Dm 0644 packaging/fedora/muhos-update-notify.service %{buildroot}%{_userunitdir}/muhos-update-notify.service
install -Dm 0644 packaging/fedora/muhos-update-notify.timer %{buildroot}%{_userunitdir}/muhos-update-notify.timer
install -Dm 0644 packaging/fedora/muhos-update.service %{buildroot}%{_unitdir}/muhos-update.service
install -Dm 0644 packaging/fedora/muhos-update.timer %{buildroot}%{_unitdir}/muhos-update.timer
# How MuhOS updates (manual, notify, auto), written by muhos-update --mode.
install -d %{buildroot}%{_sysconfdir}/muhos
touch %{buildroot}%{_sysconfdir}/muhos/update.conf
install -Dm 0644 packaging/fedora/pam-serpantinum %{buildroot}%{_sysconfdir}/pam.d/serpantinum
install -Dm 0644 packaging/fedora/dconf/profile-muhos %{buildroot}%{_sysconfdir}/dconf/profile/muhos
install -Dm 0644 packaging/fedora/dconf/00-muhos %{buildroot}%{_sysconfdir}/dconf/db/muhos.d/00-muhos

%check
bash -n %{buildroot}%{_bindir}/muhos-session
sh -n %{buildroot}%{_libexecdir}/%{name}/muhos-shell
sh -n %{buildroot}%{_libexecdir}/%{name}/muhos-terminal
bash -n %{buildroot}%{_bindir}/muhos-update
bash -n %{buildroot}%{_libexecdir}/%{name}/muhos-install
for f in %{buildroot}%{_datadir}/%{name}/bin/*; do bash -n "$f"; done
desktop-file-validate %{buildroot}%{_datadir}/applications/muhos-settings.desktop
desktop-file-validate %{buildroot}%{_datadir}/applications/muhos-sound.desktop
desktop-file-validate %{buildroot}%{_datadir}/applications/muhos-apps.desktop
python3 -I tools/asset-inventory --strict

%post
dconf update &>/dev/null || :
%systemd_post muhos-update.timer
%systemd_user_post muhos-update-notify.timer

%preun
%systemd_preun muhos-update.timer muhos-update.service
%systemd_user_preun muhos-update-notify.timer

%postun
dconf update &>/dev/null || :
%systemd_postun muhos-update.timer

%files
%license LICENSE.md NOTICE ASSETS.md src/assets/fonts/LICENSES
%license src/assets/sounds/SOURCES.md src/assets/sounds/LICENSES
%doc README.md FORK.md CHANGES-FROM-UPSTREAM.md packaging/fedora/README.fedora.md
%{_bindir}/muhos
%{_bindir}/muhosd
%{_bindir}/muhos-session
%{_bindir}/muhos-update
%{_unitdir}/muhos-update.service
%{_unitdir}/muhos-update.timer
%{_userunitdir}/muhos-update-notify.service
%{_userunitdir}/muhos-update-notify.timer
%dir %{_sysconfdir}/muhos
%ghost %config(noreplace) %{_sysconfdir}/muhos/update.conf
%{_libexecdir}/%{name}/
%{_datadir}/%{name}/
%{_datadir}/wayland-sessions/muhos.desktop
%{_datadir}/applications/muhos-settings.desktop
%{_datadir}/applications/muhos-sound.desktop
%{_datadir}/icons/hicolor/scalable/apps/muhos-sound.svg
%{_datadir}/applications/muhos-apps.desktop
%{_datadir}/icons/hicolor/scalable/apps/muhos-apps.svg
%{_userunitdir}/muhos-shell.service
%{_userunitdir}/muhos-session.target
%config(noreplace) %{_sysconfdir}/pam.d/serpantinum
%{_sysconfdir}/dconf/profile/muhos
%dir %{_sysconfdir}/dconf/db/muhos.d
%{_sysconfdir}/dconf/db/muhos.d/00-muhos
%ghost %verify(not md5 size mtime mode) %{_sysconfdir}/dconf/db/muhos

%files titlebars
%license LICENSE.md
%{_libdir}/%{name}/titlebars.so

%changelog
* Thu Dec 17 2026 MuhOS contributors - 0.1.5-1
- Update checks work for package installs again: the release matcher
  accepts arch RPMs (the package went x86_64 with the titlebars
  subpackage) and the background timers check GitHub instead of
  reporting the installed version as remote
- Menu-bar modules get a subtle themed capsule so the upstream faces
  stay legible on bright and dark wallpapers
- Settings > Theme: light/dark appearance switch that also switches
  the GTK theme of MuhOS apps

* Tue Dec 15 2026 MuhOS contributors - 0.1.4-1
- App grid folders: drag an app onto another to group them into a
  folder; click to open, drag out to remove
- Title bars for apps without client-side decorations (Qt, Electron,
  X11): a hyprbars plugin draws a bar with close, minimise and zoom
  buttons on windows that request server-side decorations
- Feedback entry points: Send Feedback in the logo menu and guide,
  backed by a new feedback page on the website

* Wed Nov 25 2026 MuhOS contributors - 0.1.3-1
- Windows cascade like Windows 11: each new window opens a step down and
  right of the previous one, so several windows of the same app no longer
  stack exactly on top of each other and look like one window
- A window restored from the dock or the app menu returns to the
  workspace it was minimised on, not always the first one
- Clicking a window in the dock, the app menu or Mission Control really
  raises it now: Hyprland 0.57's bring_to_top takes no window argument
  and the call was failing

* Wed Nov 25 2026 MuhOS contributors - 0.1.2-1
- Dock: live window previews above the icon for apps with several windows;
  clicking one raises and focuses it, like the macOS dock
- Clicking a window in the dock, the app menu or Mission Control always
  raises it, even when floating or just unminimised
- Menu bar: centre modules chosen in Settings > Bar show colours and take
  clicks again

* Wed Nov 25 2026 MuhOS contributors - 0.1.1-1
- Apps open in their own systemd scopes: they no longer count as the
  shell's memory or stop when the shell restarts or you log out
- Menu bar shows the modules chosen in Settings > Bar
- Dark Style works with colour presets (macOS <-> macOS Dark) and switches
  MuhOS's light and dark wallpapers
- Music: covers embedded in the file; names the real output device
- Mission Control (Super+G, three fingers up)
- App grid: press and hold to move apps
- Translations for MuhOS's own wording; French

* Wed Nov 25 2026 MuhOS contributors - 0.1.0-1
- First release, the same software as 0.1.0-0.19 (pre-release 9)

* Wed Nov 25 2026 MuhOS contributors - 0.1.0-0.19
- Zoom/maximize makes a window fill the screen as an ordinary window, as on
  macOS: Hyprland's maximize is a kind of full screen that stayed above
  every other window and took focus back, so other windows seemed frozen
  while e.g. a maximized Chrome window was open

* Wed Nov 25 2026 MuhOS contributors - 0.1.0-0.18
- muhos-update: update MuhOS from the terminal; Settings' Update runs it
- Choose how MuhOS updates: manually (default), notify once a day, or
  install automatically (muhos-update --mode; asked by the installer)
- Installer: file sizes, total download, progress bars and numbered steps
- Nothing refers to upstream Serpantinum's releases any more

* Wed Nov 25 2026 MuhOS contributors - 0.1.0-0.17
- Logout no longer leaves a black screen (the logout script was killed with
  the shell before it told Hyprland to exit)
- Windows: click to focus, Super/Alt+Tab to switch, new windows cascade,
  apps may raise their own new windows; minimize with Super+M or the app
  menu, restore from the dock (Music moves to Super+Shift+M)
- Dock opens apps pinned from a running window (e.g. Google Chrome)
- App grid in pages, as in Launchpad
- Updates: Settings checks MuhOS releases when opened and Update runs the
  installer ("sudo dnf upgrade" could not find MuhOS updates)

* Wed Nov 25 2026 MuhOS contributors - 0.1.0-0.16
- Screens scale automatically: HiDPI screens (e.g. 4K laptops) were at
  scale 1, so text was tiny (found on real hardware)
- Terminal shortcut, launcher and dock no longer assume kitty: muhos-terminal
  opens whichever terminal is installed (Ptyxis on Fedora Workstation);
  no Terminal pin for new users
- Wallpapers from anywhere: "Choose picture…" in the wallpaper picker and
  Settings, and "Choose folder…" in Settings, open the file chooser (every
  folder and disk); a chosen picture is applied and its folder remembered
- The dock stays visible when a window is maximized (only real full screen
  hides it) and shows open apps that aren't pinned
- No minimise button: Hyprland ignores apps' minimise requests
- App grid readable on any wallpaper (dark backdrop, white labels); app icons
  given as file paths show in the grid and search

* Tue Nov 24 2026 MuhOS contributors - 0.1.0-0.15
- Equaliser on PipeWire's filter-chain instead of EasyEffects, with a new
  glass Equaliser window and control-centre toggle; settings survive reboots
- Recommend ladspa-swh-plugins (equaliser dynamics) instead of EasyEffects
- App grid (macOS Apps view) with an "Apps" entry pinned first in the dock
- One-command installer on the website

* Tue Nov 24 2026 MuhOS contributors - 0.1.0-0.14
- macOS look: menu bar with logo menu, app name and clock on the right;
  floating windows; WhiteSur GTK theme and icons, Inter font and left-hand
  window buttons for apps in the MuhOS session only (own dconf profile)
- macOS and macOS Dark theme presets; soft window shadows, new animations
- Fixed-size windows (Settings, calendar) shrink to fit small screens
- Default pinned dock apps for new users
- Settings: readable icons on light themes; accent colour choice in Theme
- Dark mode: apps use libadwaita's dark style (WhiteSur's dark variant breaks
  GNOME 50 apps); notification centre opens under the clock

* Sun Oct 25 2026 MuhOS contributors - 0.1.0-0.13
- Sound app entry and icon for the MuhOS sound window; close button on it
- Control centre: arrow beside the volume slider opens the sound window

* Sun Oct 25 2026 MuhOS contributors - 0.1.0-0.12
- macOS-style glass: frosted blur, glass dock with magnification, Spotlight-style
  launcher, notification banners and centre, on-screen indicator, lock screen
- Settings window: close button no longer covers the page's controls
- New users get the MuhOS dock settings at first login

* Mon Oct 19 2026 MuhOS contributors - 0.1.0-0.11
- Hybrid menu bar and control centre; Adwaita icons replace Fluent and Material Symbols
- Blur rules per MuhOS surface (bar island, control centre, welcome screen)

* Mon Oct 19 2026 MuhOS contributors - 0.1.0-0.10
- New MuhOS bar (clean glass, Material Symbols); bar.design "classic" restores the old one

* Mon Oct 19 2026 MuhOS contributors - 0.1.0-0.9
- Fluent app icons and Material Symbols Rounded for the redesign
- Hyprland blurs behind MuhOS panels (muhos-* layer rule)

* Mon Oct 19 2026 MuhOS contributors - 0.1.0-0.8
- MuhOS Settings app entry; settings window gets a close button

* Mon Oct 19 2026 MuhOS contributors - 0.1.0-0.7
- Require hyprland-guiutils (Hyprland warned at login without it)

* Mon Oct 19 2026 MuhOS contributors - 0.1.0-0.6
- Welcome screen: drop a signal that shadowed the window's own

* Mon Oct 19 2026 MuhOS contributors - 0.1.0-0.5
- New lightweight welcome screen
- Adwaita Sans interface font, Papirus icons, native text rendering

* Mon Oct 19 2026 MuhOS contributors - 0.1.0-0.4
- MuhOS branding: logo, names in all languages, attribution, version
- First run ends on the desktop; stored version follows the package

* Sun Oct 18 2026 MuhOS contributors - 0.1.0-0.3
- Looping sounds stop when playback fails instead of respawning pw-play
- Welcome screen pause now engages when the pointer is still

* Sun Oct 18 2026 MuhOS contributors - 0.1.0-0.2
- Default wallpapers; IP geolocation off for new users; no weather fetch for 0,0
- Welcome screen pauses its animations when the pointer is idle

* Sun Oct 18 2026 MuhOS contributors - 0.1.0-0.1
- First test build, based on Serpantinum 2.2.13
