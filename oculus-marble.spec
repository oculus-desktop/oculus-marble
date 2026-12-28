# Marble: the Oculus widgets and model-service client that apps share (ADR 0041). One source, a package per Granite
# major and a toolkit-free core under all of them: Granite 6 (GTK 3: Mail, Files), Granite 7 (GTK 4: Terminal, Code,
# Stamp) and Granite 9 (GTK 4).
Name:           oculus-marble
Version:        27.0
Release:        %autorelease -b 22
Summary:        Oculus Desktop shared widgets and model service client
License:        LGPL-3.0-or-later
URL:            https://github.com/oculus-desktop/oculus-marble
# This spec lives in the source repository; the archive is "git archive" of the released commit
Source0:        %{name}-%{version}.tar.gz

BuildRequires:  meson
BuildRequires:  gcc
BuildRequires:  vala
BuildRequires:  gobject-introspection-devel
BuildRequires:  pkgconfig(glib-2.0)
BuildRequires:  pkgconfig(gio-2.0)
BuildRequires:  pkgconfig(gio-unix-2.0)
BuildRequires:  pkgconfig(libsoup-3.0)
BuildRequires:  pkgconfig(json-glib-1.0)
BuildRequires:  pkgconfig(gee-0.8)
BuildRequires:  pkgconfig(gtk4)
BuildRequires:  pkgconfig(gtk4-wayland)
BuildRequires:  pkgconfig(wayland-client)
BuildRequires:  pkgconfig(wayland-scanner)
BuildRequires:  pkgconfig(gtk+-3.0)
BuildRequires:  pkgconfig(granite)
BuildRequires:  pkgconfig(granite-7)
BuildRequires:  pkgconfig(granite-9)
BuildRequires:  pkgconfig(libadwaita-1)

%description
Marble carries what Oculus Desktop apps share and Granite does not: the Ask
panel for AI help, and the client for the desktop's model service. This source
package builds oculus-marble-core (no toolkit), oculus-marble6 (Granite 6, GTK
3), oculus-marble7 (Granite 7, GTK 4) and oculus-marble9 (Granite 9, GTK 4).

%package -n oculus-marble-core
Summary:        Oculus Marble model service client

%description -n oculus-marble-core
A client for oculus-models, the desktop's model service: which chat model to
ask, an answer that arrives in pieces, and where the model runs. It speaks to a
private socket in the user's runtime directory and nothing else.

%package -n oculus-marble-core-devel
Summary:        Development files for oculus-marble-core
Requires:       oculus-marble-core%{?_isa} = %{version}-%{release}

%description -n oculus-marble-core-devel
Headers, pkg-config and Vala files for building against oculus-marble-core.

%package -n oculus-marble6
Summary:        Oculus Marble widgets for Granite 6
Requires:       oculus-marble-core%{?_isa} = %{version}-%{release}

%description -n oculus-marble6
The Ask panel and other shared Oculus widgets, for GTK 3 apps that use Granite
6 (Mail, Files).

%package -n oculus-marble6-devel
Summary:        Development files for oculus-marble6
Requires:       oculus-marble6%{?_isa} = %{version}-%{release}
Requires:       oculus-marble-core-devel%{?_isa} = %{version}-%{release}

%description -n oculus-marble6-devel
Headers, pkg-config and Vala files for building against oculus-marble6.

%package -n oculus-marble7
Summary:        Oculus Marble widgets for Granite 7
Requires:       oculus-marble-core%{?_isa} = %{version}-%{release}

%description -n oculus-marble7
The Ask panel and other shared Oculus widgets, for GTK 4 apps that use Granite
7.

%package -n oculus-marble7-devel
Summary:        Development files for oculus-marble7
Requires:       oculus-marble7%{?_isa} = %{version}-%{release}
Requires:       oculus-marble-core-devel%{?_isa} = %{version}-%{release}

%description -n oculus-marble7-devel
Headers, pkg-config and Vala files for building against oculus-marble7.

%package -n oculus-marble9
Summary:        Oculus Marble widgets for Granite 9
Requires:       oculus-marble-core%{?_isa} = %{version}-%{release}

%description -n oculus-marble9
The Ask panel and other shared Oculus widgets, for GTK 4 apps that use Granite
9.

%package -n oculus-marble9-devel
Summary:        Development files for oculus-marble9
Requires:       oculus-marble9%{?_isa} = %{version}-%{release}
Requires:       oculus-marble-core-devel%{?_isa} = %{version}-%{release}

%description -n oculus-marble9-devel
Headers, pkg-config and Vala files for building against oculus-marble9.

%prep
%autosetup

%build
%meson -Dgranite=6,7,9
%meson_build

%install
%meson_install

%check
%meson_test

%files -n oculus-marble-core
%license LICENSE
%doc README.md
%{_libdir}/libmarble-core-1.so.*
# the Ask icon
%{_datadir}/icons/hicolor/*/actions/ai-ask*.svg

%files -n oculus-marble-core-devel
# the lint every app runs as a meson test (check-no-app-actions) and its own test
%{_bindir}/check-no-app-actions
%{_bindir}/marble-lint-test
%{_includedir}/marble-core-1/
%{_libdir}/libmarble-core-1.so
%{_libdir}/pkgconfig/marble-core-1.pc
%{_datadir}/vala/vapi/marble-core-1.vapi
%{_datadir}/vala/vapi/marble-core-1.deps
%{_datadir}/gir-1.0/MarbleCore-1.gir

%files -n oculus-marble6
%license LICENSE
%{_libdir}/libmarble-6.so.*

%files -n oculus-marble6-devel
%{_includedir}/marble-6/
%{_libdir}/libmarble-6.so
%{_libdir}/pkgconfig/marble-6.pc
# the vapi and, from 27.0-6, its .deps
%{_datadir}/vala/vapi/marble-6.*

%files -n oculus-marble7
%license LICENSE
%{_libdir}/libmarble-7.so.*

%files -n oculus-marble7-devel
%{_includedir}/marble-7/
%{_libdir}/libmarble-7.so
%{_libdir}/pkgconfig/marble-7.pc
# the vapi and, from 27.0-6, its .deps
%{_datadir}/vala/vapi/marble-7.*

%files -n oculus-marble9
%license LICENSE
%{_libdir}/libmarble-9.so.*

%files -n oculus-marble9-devel
%{_includedir}/marble-9/
%{_libdir}/libmarble-9.so
%{_libdir}/pkgconfig/marble-9.pc
# the vapi and, from 27.0-6, its .deps
%{_datadir}/vala/vapi/marble-9.*

%changelog
%autochangelog
