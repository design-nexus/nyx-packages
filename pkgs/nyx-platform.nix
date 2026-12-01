# nyx-platform from nyx-core: NyxOS desktop jobs (Wi-Fi band, connection details, speed
# test, captive-portal sign-in, DNS provider, restarting Wi-Fi and Bluetooth, Taildrop)
# with stable arguments and output. Apps run `nyx-platform JOB`. It uses nmcli, ip,
# ping (a setuid wrapper), curl and tailscale from the system's PATH.
{
  nyx,
  src,
}:
nyx.buildWorkspace {
  pname = "nyx-platform";
  inherit src;
  cargoBuildFlags = [
    "-p"
    "nyx-platform"
    "--features"
    "cli"
  ];
  cargoTestFlags = [
    "-p"
    "nyx-platform"
    "--features"
    "cli"
  ];
  # The jobs it does, which apps read (nyx_platform::installed_jobs) instead of the list
  # they were built with.
  postInstall = ''
    mkdir -p $out/share/nyx-platform
    $out/bin/nyx-platform jobs > $out/share/nyx-platform/jobs
  '';
  meta = {
    description = "Desktop jobs for NyxOS (nmcli, Tailscale, display, power)";
    homepage = "https://github.com/design-nexus/nyx-core";
    mainProgram = "nyx-platform";
  };
}
