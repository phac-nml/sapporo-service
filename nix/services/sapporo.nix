{
  pkgs,
  lib,
  config,
  ...
}:

with lib;

let
  cfg = config.services.sapporo;
  port = config.processes.sapporo.ports.http.value;

  # Sapporo runs SAPPORO_RUN_SH via a hardcoded /bin/bash (bash 3.2 on macOS),
  # which can't parse run.sh's `[[ -v VAR ]]` (bash >= 4.2), so runs stay
  # QUEUED. Point it at a wrapper that execs run.sh under Nix bash instead.
  runSh =
    if pkgs.stdenv.isDarwin then
      toString (
        pkgs.writeShellScript "sapporo-run-sh" ''
          exec ${getExe pkgs.bash} ${escapeShellArg cfg.runSh} "$@"
        ''
      )
    else
      cfg.runSh;
in
{
  options.services.sapporo = {
    enable = mkEnableOption "the sapporo WES service";

    package = mkOption {
      type = types.package;
      default = config.outputs.sapporo-service;
      defaultText = literalExpression "config.outputs.sapporo-service";
      description = "The sapporo-service package to run.";
    };

    runSh = mkOption {
      type = types.str;
      default = "${config.outputs.run-irida-next}/bin/run.sh";
      defaultText = literalExpression ''"''${config.outputs.run-irida-next}/bin/run.sh"'';
      description = "Path to the run.sh script used to execute workflows (SAPPORO_RUN_SH). On macOS it is wrapped to run under Nix bash.";
    };

    host = mkOption {
      type = types.str;
      default = "0.0.0.0";
      description = "Host address the service binds to (SAPPORO_HOST).";
    };

    port = mkOption {
      type = types.port;
      default = 1122;
      description = "Base port for the service; the next free port is allocated if taken (SAPPORO_PORT).";
    };

    runDir = mkOption {
      type = types.str;
      default = "${config.devenv.state}/sapporo-runs";
      defaultText = literalExpression ''"''${config.devenv.state}/sapporo-runs"'';
      description = "Directory where workflow runs are stored (SAPPORO_RUN_DIR).";
    };

    debug = mkOption {
      type = types.bool;
      default = true;
      description = "Enable debug mode (SAPPORO_DEBUG).";
    };

    skipChownOutputs = mkOption {
      type = types.bool;
      default = true;
      description = "Skip chowning run outputs (SKIP_CHOWN_OUTPUTS).";
    };

    nextflowConfig = mkOption {
      type = types.nullOr types.lines;
      default = ''
        docker {
        	enabled = true
        	runOptions = '--network host'
        }
      '';
      description = "Contents written to `<runDir>/.nextflow/config` before the service starts. Set to null to skip.";
    };

    extraEnv = mkOption {
      type = types.attrsOf types.str;
      default = { };
      description = "Additional environment variables passed to the service.";
    };
  };

  config = mkIf cfg.enable {
    processes.sapporo = {
      exec = "${cfg.package}/bin/sapporo";
      ports.http.allocate = cfg.port;
      env = {
        PYTHONPATH = "${cfg.package}/${config.languages.python.package.sitePackages}";
        SKIP_CHOWN_OUTPUTS = if cfg.skipChownOutputs then "True" else "False";
        SAPPORO_HOST = cfg.host;
        SAPPORO_PORT = toString port;
        SAPPORO_DEBUG = if cfg.debug then "True" else "False";
        SAPPORO_RUN_SH = runSh;
        SAPPORO_RUN_DIR = cfg.runDir;
      }
      // cfg.extraEnv;
      ready = {
        exec = "${pkgs.curl}/bin/curl -fsS http://127.0.0.1:${toString port}/service-info > /dev/null";
        initial_delay = 2;
        probe_timeout = 4;
        failure_threshold = 10;
      };
    };

    tasks."sapporo:setup-data" = {
      exec = ''
        mkdir -p ${escapeShellArg cfg.runDir}
      ''
      + optionalString (cfg.nextflowConfig != null) ''
        mkdir -p ${escapeShellArg "${cfg.runDir}/.nextflow"}
        cat > ${escapeShellArg "${cfg.runDir}/.nextflow/config"} <<'EOF'
        ${cfg.nextflowConfig}EOF
      '';
      before = [ "devenv:processes:sapporo" ];
    };
  };
}
