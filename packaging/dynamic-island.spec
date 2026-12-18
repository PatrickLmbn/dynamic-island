Name:           dynamic-island
Version:        1.0.0
Release:        1%{?dist}
Summary:        Standalone floating Dynamic Island for KDE Plasma 6 on Wayland

License:        GPL-3.0-or-later
URL:            https://github.com/PatrickLmbn/dynamic-island
Source0:        %{name}-%{version}.tar.gz

BuildRequires:  cmake
BuildRequires:  extra-cmake-modules
BuildRequires:  gcc-c++
BuildRequires:  qt6-qtbase-devel
BuildRequires:  qt6-qtdeclarative-devel
BuildRequires:  kf6-kconfig-devel
BuildRequires:  kf6-kglobalaccel-devel
BuildRequires:  layer-shell-qt-devel

Requires:       kf6-kirigami
Requires:       wireplumber
Requires:       pulseaudio-utils
Recommends:     wl-clipboard
Recommends:     curl
Recommends:     kde-connect

%description
A standalone floating Dynamic Island overlay for KDE Plasma 6 on Wayland,
featuring media controls, a Plasma-style System Tray with DBusMenu, native
KIO copy controls, Calendar with weather and .ics events, Clipboard History,
Drag-and-Drop File Shelf, Pomodoro/Stopwatch, Mic/Camera/Recording privacy
indicators, and KDE Connect integration.

%prep
%autosetup

%build
%cmake -DCMAKE_BUILD_TYPE=Release
%cmake_build

%install
%cmake_install
install -D -m 0644 packaging/polkit/50-dynamic-island-wifi-scan.rules \
    %{buildroot}%{_datadir}/polkit-1/rules.d/50-dynamic-island-wifi-scan.rules

%files
%license LICENSE
%doc README.md
%{_bindir}/dynamic-island
%{_datadir}/applications/dynamic-island.desktop
%{_datadir}/polkit-1/rules.d/50-dynamic-island-wifi-scan.rules
