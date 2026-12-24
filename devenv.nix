{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:

{
  imports = [ ./nix/services/sapporo.nix ];

  overlays = [
    (final: prev: {
      nextflow = inputs.nextflow-pin.legacyPackages.${prev.stdenv.hostPlatform.system}.nextflow.overrideAttrs (oldAttrs: {
        system = prev.stdenv.hostPlatform.system;
        postPatch = ''
          substituteInPlace modules/nextflow/src/main/groovy/nextflow/executor/BashWrapperBuilder.groovy \
            --replace-fail "['/bin/bash'," "['${prev.bash}/bin/bash'," \
            --replace-fail "if( containerBuilder ) {" "if( containerBuilder ) {
                      launcher = launcher.replaceFirst(\"/nix/store/.*/bin/bash\", \"/bin/bash\")"
        '';
      });
    })
  ];

  # https://devenv.sh/packages/
  packages = with pkgs; [
    docker-client
    file
    git
    nextflow
  ];

  # https://devenv.sh/languages/
  languages.python = {
    enable = true;
    package = pkgs.python314;
    uv.enable = true;
  };

  outputs = {
    sapporo-service = config.languages.python.import ./. {};
    run-irida-next = pkgs.stdenv.mkDerivation {
      name = "run-irida-next";
      src = ./.;
      installPhase = ''
        mkdir -p $out/bin
        cp sapporo/run_irida_next.sh $out/bin/run.sh
        chmod +x $out/bin/run.sh
      '';
    };
  };

  # https://devenv.sh/services/
  services.sapporo.enable = true;

  # See full reference at https://devenv.sh/reference/options/
}
