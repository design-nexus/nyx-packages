# Nyx Administrator Prompt: NyxOS's polkit authentication agent, one card in the Nyx
# theme that checks the password through polkit's helper socket. From the nyx-greeter
# repository, which it shares its sign-in pieces with.
{
  nyx,
  src,
  gtk4-layer-shell,
}:
nyx.buildApp {
  pname = "nyx-prompt";
  inherit src;
  cargoBuildFlags = [
    "-p"
    "nyx-prompt"
  ];
  cargoTestFlags = [
    "-p"
    "nyx-prompt"
  ];
  buildInputs = [ gtk4-layer-shell ];
  postInstall = ''
    mkdir -p $out/share/dbus-1/services
    cat > $out/share/dbus-1/services/org.gnome.keyring.SystemPrompter.service <<EOF
    [D-BUS Service]
    Name=org.gnome.keyring.SystemPrompter
    Exec=$out/bin/nyx-prompt
    SystemdService=nyx-prompt.service
    EOF
  '';
  meta = {
    description = "Nyx Administrator Prompt: NyxOS's polkit authentication agent";
    homepage = "https://github.com/design-nexus/nyx-greeter";
    mainProgram = "nyx-prompt";
  };
}
