# Keep the current Store and Welcome releases compatible with the system catalog.
# Once an app pins a newer reader itself, its source and Cargo.lock take over.
{
  nyx,
  src,
  manifest,
}:
let
  old = "3f3c454cdf34cfce571a5ff3802a25817e9301f9";
  new = "b8baf51f364e2871c9494b04d8fea0b9070243ed";
  hash = "sha256-u2F6mKf0mJ5LhtSg4sfDHRSYYbIV2nIOf66PB/RNFr0=";
  lock = nyx.cargoLock src;
  contents = builtins.readFile lock.lockFile;
  patched = builtins.replaceStrings
    [ old "https://github.com/nyxos-project/nyx-system.git" ]
    [ new "https://github.com/design-nexus/nyx-system.git" ]
    contents;
  sources = [
    "git+https://github.com/design-nexus/nyx-system.git?rev=${old}#${old}"
    "git+https://github.com/nyxos-project/nyx-system.git?rev=${old}#${old}"
  ];
  packages = builtins.filter (p: builtins.elem (p.source or "") sources) (builtins.fromTOML contents).package;
in
if packages == [ ] then
  { }
else
  {
    cargoLock = {
      lockFileContents = patched;
      outputHashes =
        lock.outputHashes
        // builtins.listToAttrs (
          map (p: {
            name = "${p.name}-${p.version}";
            value = hash;
          }) packages
        );
    };
    postPatch = ''
      substituteInPlace Cargo.lock --replace-quiet https://github.com/nyxos-project/nyx-system.git https://github.com/design-nexus/nyx-system.git
      substituteInPlace Cargo.lock ${manifest} --replace-fail ${old} ${new}
      # The pinned theme crate uses nyx-config from the same Git workspace.
      substituteInPlace "$cargoDepsCopy/nyx-theme-core-0.2.0/Cargo.toml" \
        --replace-fail ${old} ${new}
    '';
  }
