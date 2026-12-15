# titlebars.so — hyprbars plugin for MuhOS

Server-side title bars for Hyprland windows, from
[omarchy-hyprland-titlebars](https://github.com/omacom/omarchy-hyprland-titlebars)
(a Hyprland 0.56+ Lua-API fork of hyprbars). MuhOS uses it to give
apps without client-side decorations (CSD) a macOS-style bar with
close/minimize/maximize buttons; apps that draw their own decorations keep
them via the `hyprbars:no_bar = "csd"` window rule in `config/muhos.lua`.

`titlebars.so` here is a **prebuilt binary**: it only links libc/libstdc++
(all Hyprland symbols resolve inside the compositor at `dlopen`), but it is
compiled against the headers of a specific Hyprland version and refuses to
load on any other (`PLUGIN_API_VERSION` check). It currently targets the
Hyprland version in `Requires:` of `muhos.spec` (0.57.2 at time of writing).
When MuhOS bumps Hyprland, rebuild it with `build.sh` and replace the file.

## Layout

- Installed by `muhos.spec` to `%{_libdir}/%{name}/titlebars.so`
  (`/usr/lib64/muhos/titlebars.so`).
- Loaded from `packaging/fedora/hypr/muhos.lua` via `hl.plugin.load()`; the
  bar config and the three traffic-light buttons are registered on the Lua
  namespace `hl.plugin.hyprbars` once the plugin is up (Hyprland reloads the
  config once after loading a new plugin, so the guarded block runs then).

## Rebuilding

`build.sh` automates the compile but needs a prepared header prefix first,
because Fedora's COPR Hyprland packages ship no `-devel`/pkg-config files.
Inside a Fedora container:

```sh
# 1. Devel dependencies, extracted to a scratch prefix.
mkdir -p /tmp/hypr-rpms /tmp/hypr-root
cd /tmp/hypr-rpms
for p in aquamarine-devel hyprcursor-devel hyprgraphics-devel hyprlang-devel \
         hyprutils-devel hyprwayland-scanner-devel hyprland-protocols-devel \
         libdisplay-info-devel libdrm-devel libinput-devel wayland-protocols-devel; do
  dnf download --resolve "$p" || dnf download "$p"
done
for r in *.rpm; do rpm2cpio "$r" | cpio -idm --quiet -D /tmp/hypr-root; done

# 2. Hyprland source at the packaged tag; headers live under src/ and the
#    generated protocol bindings under protocols/ (a partial CMake configure
#    generates them, or run hyprwayland-scanner over the protocol XMLs as the
#    Hyprland build does). src/version.h is also CMake-generated.
git clone --depth 1 --branch vX.Y.Z https://github.com/hyprwm/Hyprland /tmp/hypr-src
# ... produce /tmp/hypr-src/src/version.h and /tmp/hypr-src/protocols/*.hpp,
#     then copy src/ and protocols/ into /tmp/hypr-root/usr/include/hyprland/.

# 3. Fix the devel .so symlinks: they point at runtime SONAMEs that live in
#    the system libdir, not the extraction prefix. For each broken link,
#    point the SONAME at the copy in /usr/lib64, e.g.:
#      ln -sf /usr/lib64/libdrm.so.2   /tmp/hypr-root/usr/lib64/libdrm.so.2
#      ln -sf /usr/lib64/libinput.so.10 /tmp/hypr-root/usr/lib64/libinput.so.10

# 4. Build.
packaging/fedora/hypr/titlebars/build.sh /tmp/out
cp /tmp/out/titlebars.so packaging/fedora/hypr/titlebars/titlebars.so
```

The upstream sources used for the shipped binary are
`omarchy-hyprland-titlebars@main` and Hyprland `v0.57.2`
(`11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947`).
