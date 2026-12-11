class_name ServerConfig
## Where the Nakama game server lives. The host can also be changed in the app
## (Sign-in screen > Server), which is handy for testing on your home network.

## Your PC's address on your Wi-Fi while testing (e.g. 192.168.1.50),
## later the address of the cloud server.
const DEFAULT_HOST := "127.0.0.1"
const PORT := 7350
const SCHEME := "http"          # use "https" once the server has a certificate
## Must match the server's --socket.server_key. Change both before going public.
const SERVER_KEY := "defaultkey"
const TIMEOUT := 6
