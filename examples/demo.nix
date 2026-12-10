let
  port = 8080;
  mkService = { host, path ? "/health" }: "http://${host}:${toString port}${path}";
  services = rec {
    defaultHost = "127.0.0.1";
    health = mkService { host = defaultHost; };
    unused = throw "this field remains lazy";
  };
in {
  endpoint = services.health;
  ports = builtins.map (offset: port + offset) [ 0 1 2 ];
  ready = services ? health;
}
