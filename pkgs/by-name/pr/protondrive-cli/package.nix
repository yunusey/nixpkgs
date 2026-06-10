{
  lib,
  stdenv,
  bun,
  fetchFromGitHub,
  glib,
  libffi,
  libgcrypt,
  libgpg-error,
  libsecret,
  libselinux,
  makeWrapper,
  nix-update-script,
  pcre2,
  util-linux,
  writableTmpDirAsHomeHook,
  xdg-utils,
}: let
  pname = "proton-drive-cli";
  version = "0.0.1";

  secretsLibs = [
    libsecret
    glib
    pcre2
    libffi
    libselinux
    libgpg-error
    util-linux.lib
    libgcrypt.lib
  ];

  src = fetchFromGitHub {
    owner = "ProtonDriveApps";
    repo = "sdk";
    rev = "61a70d4b6e5ccd6a1634bda87335d7a17f5a7d13";
    hash = "sha256-osL19KAnKL+Qbl78YrPwE9Y8LPchZN1Mo7WbU+MjlRk=";
  };

  node_modules = stdenv.mkDerivation {
    pname = "${pname}-node_modules";
    inherit version src;

    impureEnvVars =
      lib.fetchers.proxyImpureEnvVars
      ++ [
        "GIT_PROXY_COMMAND"
        "SOCKS_SERVER"
      ];

    nativeBuildInputs = [
      bun
      writableTmpDirAsHomeHook
    ];

    dontConfigure = true;

    buildPhase = ''
      runHook preBuild

      export BUN_INSTALL_CACHE_DIR=$(mktemp -d)

      cd js/cli

      bun install \
        --cpu="*" \
        --frozen-lockfile \
        --ignore-scripts \
        --no-progress \
        --os="*"

      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out
      find . -type d -name node_modules -exec cp -R --parents {} $out \;

      runHook postInstall
    '';

    dontFixup = true;

    outputHash = "sha256-8F1wphESKqr9s00BPH6gClkxsOuuMQBpRsL8yx+FHms=";
    outputHashAlgo = "sha256";
    outputHashMode = "recursive";
  };
in
  stdenv.mkDerivation {
    inherit pname version src;

    nativeBuildInputs = [
      bun
      makeWrapper
      writableTmpDirAsHomeHook
    ];
    buildInputs = secretsLibs;

    env.CLI_VERSION = version;
    env.JS_VERSION = version;
    env.SENTRY_DSN = "";

    configurePhase = ''
      runHook preConfigure

      cp -R ${node_modules}/. .
      patchShebangs node_modules

      runHook postConfigure
    '';

    buildPhase = ''
      runHook preBuild

      cd js/cli
      bun run build

      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall

      install -Dm755 release/proton-drive $out/bin/proton-drive
      wrapProgram $out/bin/proton-drive \
        --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath secretsLibs}" \
        --prefix PATH : ${lib.makeBinPath [xdg-utils]}

      runHook postInstall
    '';

    dontStrip = true;

    doInstallCheck = false;

    passthru.updateScript = nix-update-script {
      extraArgs = [
        "--subpackage"
        "node_modules"
      ];
    };

    meta = {
      description = "Command-line interface for Proton Drive";
      longDescription = ''
        Proton Drive CLI enables scripting backups, uploads, downloads,
        and sharing workflows against your Proton Drive cloud storage,
        with machine-readable output for automation.
      '';
      homepage = "https://github.com/ProtonDriveApps/sdk";
      license = lib.licenses.mit;
      maintainers = with lib.maintainers; [yunusey];
      mainProgram = "proton-drive";
      platforms = [
        "aarch64-linux"
        "x86_64-linux"
      ];
    };
  }
