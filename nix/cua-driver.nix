{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  libX11,
  libXi,
  libxkbcommon,
  libgcc,
}:

stdenv.mkDerivation rec {
  pname = "cua-driver";
  version = "0.52.0";

  src = fetchurl {
    url = "https://github.com/trycua/cua/releases/download/cua-driver-rs-v${version}/cua-driver-rs-${version}-linux-x86_64-binary.tar.gz";
    hash = "sha256-VcmexBdxcLGkQKXv1B5Vusrh6f4lfJbc2eW4HvkIUDY=";
  };

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [
    libX11
    libXi
    libxkbcommon
    libgcc
  ];

  sourceRoot = ".";
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/libexec/cua-driver $out/bin
    install -m755 cua-driver cua-cursor-theme $out/libexec/cua-driver/
    install -m644 libcua_driver_sdk.so cua_driver_node_runtime.node cua_driver_abi.h $out/libexec/cua-driver/
    cp -r wayland-helper $out/libexec/cua-driver/

    ln -s ../libexec/cua-driver/cua-driver $out/bin/cua-driver
    ln -s ../libexec/cua-driver/cua-cursor-theme $out/bin/cua-cursor-theme

    runHook postInstall
  '';

  meta = with lib; {
    description = "Computer-use driver for Hermes Computer Use (cua-driver-rs)";
    homepage = "https://github.com/trycua/cua";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "cua-driver";
  };
}
