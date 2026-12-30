# wsxwm + cterm for NixOS (proprietary Nvidia, no X11).
# Put this next to configuration.nix and add ./wsxwm.nix to its imports.
{ pkgs, ... }:

let
  github = repo: rev: sha256: fetchTarball {
    url = "https://github.com/${repo}/archive/${rev}.tar.gz";
    inherit sha256;
  };

  # Drawing library. This fork has a GBM/EGL backend for Nvidia's own driver.
  neuwld = pkgs.stdenv.mkDerivation {
    pname = "neuwld";
    version = "unstable-2026-12-22";
    src = github "violetlillys/neuwld"
      "8805f3639a72341821738b5680d8814e47b78fdd"
      "1kl38817fw9ms9k57awvg9ncn2jihzks3w76f14qm9ihv51rqn83";
    nativeBuildInputs = with pkgs; [ meson ninja pkg-config wayland-scanner ];
    propagatedBuildInputs = with pkgs; [
      fontconfig freetype pixman wayland libdrm libgbm libGL
    ];
    mesonFlags = [ "-Ddrivers=gbm" ];
  };

  # Compositor library that wsxwm is built on.
  neuswc = pkgs.stdenv.mkDerivation {
    pname = "neuswc";
    version = "unstable-2026-12-22";
    src = github "violetlillys/neuswc"
      "098d79260f5d176ab523f04a396796ad002cc740"
      "0j9ah11n1qcjys497jh7nh4i6g0iichfkihgrdm1d6bw1g8aif76";
    # Nix can't build setuid files; security.wrappers below does that part.
    postPatch = ''
      substituteInPlace launch/meson.build --replace-fail rwsr-xr-x rwxr-xr-x
    '';
    nativeBuildInputs = with pkgs; [ meson ninja pkg-config wayland-scanner ];
    propagatedBuildInputs = [ neuwld ] ++ (with pkgs; [
      wayland wayland-protocols libxkbcommon libinput udev pixman libdrm
    ]);
    mesonFlags = [ "-Dxwayland=disabled" "-Dextra=false" ];
  };

  wsxwm = pkgs.stdenv.mkDerivation {
    pname = "wsxwm";
    version = "unstable-2026-10-23";
    src = github "uint23/wsxwm"
      "b5d5315d60629d0a9e8b66e9154bd5b5601466c4"
      "053d8w56i25vr1j2wpq1sr35c37q8b1x96yqxbp6ccg9j9q19dms";
    # patches = [ ./my-wsxwm.patch ];
    postPatch = ''
      substituteInPlace Makefile \
        --replace-fail "libudev xcb xcb-composite xcb-ewmh xcb-icccm" "libudev"
      substituteInPlace source/config.h --replace-fail dmenu_run wmenu-run
    '';
    nativeBuildInputs = [ pkgs.pkg-config ];
    buildInputs = [ neuswc ];
    installPhase = "install -Dm755 wsxwm $out/bin/wsxwm";
  };

  maus = github "uint23/maus"
    "789cdb4df801baa9cd91442ea06ee48ecae4da29"
    "087f6rh1y3lwwyq9b6pzd1rv3h699jbnpl0b3l43z7wx0ggbc8mi";

  cterm = pkgs.stdenv.mkDerivation {
    pname = "cterm";
    version = "unstable-2026-12-05";
    src = github "uint23/cterm"
      "a5e782736413fb201c7c616bf5e0b52a46c4f9b0"
      "01an3faavdmfn918i9m543mf82yszbxpn505nwm16a2vsinasyvy";
    # patches = [ ./my-cterm.patch ];
    # cterm only reads BDF fonts. 16x32 suits 4K; 12x24 and 8x16 also exist.
    postPatch = ''
      cp -r ${maus} subprojects/libmaus
      chmod -R u+w subprojects/libmaus
      substituteInPlace config.def.h --replace-fail '"monospace.bdf"' \
        '"${pkgs.spleen}/share/fonts/misc/spleen-16x32.bdf"'
    '';
    nativeBuildInputs = with pkgs; [ meson ninja pkg-config wayland-scanner ];
    buildInputs = with pkgs; [ wayland wayland-protocols libxkbcommon ];
    mesonFlags = [ "-Dwindow_backend=wayland" ];
  };
in
{
  # foot is a backup terminal in case cterm misbehaves.
  environment.systemPackages = [ wsxwm cterm pkgs.wmenu pkgs.wlr-randr pkgs.foot ];

  # The launcher opens the GPU and input devices, so it has to run as root.
  security.wrappers.swc-launch = {
    owner = "root";
    group = "root";
    setuid = true;
    source = "${neuswc}/bin/swc-launch";
  };
}
