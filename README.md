# HaskellHost
 A configurable general HTTP server with support for modern features such as:
 - Server side proxy with whitelist
 - Configurable rate-limiting
 - API Key/Secret storage
 - Hot-reloading for development

# How to start
Haskell host reads a configuration and runs a webserver on them. Simply write the configuration and then `cabal run` or `cabal build` and run the executable, the configuration support various levels of complexity

# Configuration syntax
A configuration is the specification for the webserver and built by the following components:
### Initialise script
### Hosting port
### Website folder
### Production flag
### Whitelist
### Secrets
### Rate-limit

# Server CLI
HaskellHost provides an interactive command-line interface for application management:
- `:stop` -- stops the server
- `:start` -- starts the server
- `:start <port>` -- starts the server on another port
- `:restart` -- restarts the server
- `:restart <port>` -- restarts the server on another port
- `:status` -- prints thr server status
- `:kill` -- stops HaskellHost
- `:help` -- lists the commands

# Dynamic routing
When the `production = false`, HaskellHost uses dynamic routing for serving website files. Whenever the static files in your project folder are updated, the server automatically serves the latest versions — no need to restart.

# Rate-limiting
todo

# Secrets
HaskellHost keeps your secrets on the server side for its proxy. Information you cannot keep on your front-end can be stored by HaskellHost.
### No secrets
No secrets are to explicitly state you will not be supplying environment variables or a file.

### Secrets from file
Secret files are environement files like `secrets.env` with `KEY=VALUE` pairs. Env files are intended for development and not production.

### Secrets from environment variables
Environment variables are recommended when `production = true`, HaskellHost will issue a warning otherwise. It simply uses the environment variables on the system.

# Server-Side API Proxy
HaskellHost supports HTTP Proxy requests with or without the API secrets. It matches the incoming URL to the whitelist, does the proxy call and returns the response to the client and also supports deployments that use reverse HTTPS proxies.

### Using JavaScript on the client
Running the example website displays how this can be done. In the `/example/website/secrets.env` with `KANYE_API_KEY=kanye`, then on the front-end we can do the following:
```JS
const placeholderUrl = "https://api.${KANYE_API_KEY}.rest/";
const response = await fetch(
          `/api/proxy?url=${encodeURIComponent(placeholderUrl)}`
        );
```
The website will interpolate the string giving `https://api.kanye.rest/`, sending the request to the endpoint and forward it to the front-end. Notice that this is the same syntax as JavaScript, but without the backticks. Now the client will never see our secret "kanye" keeping it hidden on the server-side. Run the example and see for yourself using the `example-website` directory.