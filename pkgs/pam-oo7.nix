{
  cargo,
  meson,
  ninja,
  oo7,
  oo7-server,
  pkg-config,
  rustPlatform,
  rustc,
  stdenv,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "pam-oo7";
  inherit (oo7) version src cargoDeps;

  sourceRoot = "${finalAttrs.src.name}/pam";
  cargoRoot = "../";

  postPatch = ''
    substituteInPlace src/socket.rs \
      --replace-fail '"/usr/bin/oo7-daemon"' '"${oo7-server}/libexec/oo7-daemon"'
  '';

  nativeBuildInputs = [
    pkg-config
    meson
    ninja
    rustPlatform.cargoSetupHook
    rustc
    cargo
  ];

  meta = {
    inherit (oo7.meta)
      homepage
      changelog
      license
      maintainers
      platforms
      ;
    description = "${oo7.meta.description} (PAM unlock module)";
  };
})
