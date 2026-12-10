module Networking where

import Happstack.Server
import Happstack.Server.RqData (look)
import Control.Concurrent
import Control.Monad.IO.Class
import Control.Monad (msum)
import Data.Text (pack, unpack)
import qualified Data.Text as T
import qualified Network.HTTP.Simple as NW
import qualified Data.ByteString.Lazy as BL
import Parsers.Configuration
import Secrets

-- ----------------------
-- Serve files with cache disabled
-- ----------------------
-- Adds "Cache-Control" headers to prevent the browser from caching
-- so that static files (HTML, JS, CSS) are always served fresh.
noCache :: ServerPart Response -> ServerPart Response
noCache sp = do
    r <- sp
    ok $ addHeader "Cache-Control" "no-store, no-cache, must-revalidate, max-age=0" r

withCache :: ServerPart Response -> ServerPart Response
withCache sp = undefined

-- ----------------------
-- Build a fresh router each time
-- ----------------------
-- This router handles both:
--   1. API proxying with secret replacement
--   2. Serving static files from a given directory with no-cache
-- Creating a new router each time ensures updates to files or routes are reflected
createRouter :: FilePath -> [WhitelistEntry] -> Secrets -> ServerPart Response
createRouter dist whitelist secrets = msum
    [ dir "api" $ dir "proxy" $ do
          url <- look "url"
          proxy whitelist secrets (pack url)
    , noCache $ serveDirectory EnableBrowsing ["index.html"] dist
    ]

-- ----------------------
-- Convert Config to Happstack Conf
-- ----------------------
-- Only maps the port currently. Can extend for more server options.
serverConfig :: Config -> Conf
serverConfig cfg = nullConf { port = hport cfg }

-- ----------------------
-- Server CLI commands
-- ----------------------
-- Forks the server in a new thread
startServer :: Config -> Secrets -> IO ThreadId
startServer cfg secrets = do
    let conf = serverConfig cfg
        router = createRouter (folder cfg) (whitelist cfg) secrets
    forkIO $ simpleHTTP conf router

-- Start server only if it's not already running
startServerIfNotRunning :: Maybe ThreadId -> Config -> Secrets -> IO (Maybe ThreadId)
startServerIfNotRunning (Just _) _ _ = putStrLn "Server is already running." >> return (Just undefined)
startServerIfNotRunning Nothing cfg secrets = do
    tid <- startServer cfg secrets
    putStrLn $ "Server started on port " ++ show (hport cfg)
    return (Just tid)

-- Start server on a specific port if not running
startServerWithPort :: Maybe ThreadId -> Config -> Secrets -> String -> IO (Maybe ThreadId)
startServerWithPort (Just _) _ _ _ = putStrLn "Server is already running." >> return (Just undefined)
startServerWithPort Nothing cfg secrets portStr =
    case reads portStr of
        [(p, "")] -> do
            let newCfg = cfg { hport = p }
            tid <- startServer newCfg secrets
            putStrLn $ "Server started on port " ++ show p
            return (Just tid)
        _ -> putStrLn "Invalid port number." >> return Nothing

-- Stop server if running
stopServer :: Maybe ThreadId -> IO (Maybe ThreadId)
stopServer Nothing = putStrLn "Server is not running." >> return Nothing
stopServer (Just tid) = killThread tid >> putStrLn "Server stopped." >> return Nothing

-- Restart server
restartServer :: Maybe ThreadId -> Config -> Secrets -> String -> IO (Maybe ThreadId)
restartServer mTid cfg secrets portStr = do
    _ <- stopServer mTid
    let newCfg = case reads portStr of
                     [(p, "")] -> cfg { hport = p }
                     _ -> cfg
    tid <- startServer newCfg secrets
    putStrLn $ "Server restarted on port " ++ show (hport newCfg)
    return (Just tid)

-- Print server status
serverStatus :: Maybe ThreadId -> Config -> IO (Maybe ThreadId)
serverStatus mTid cfg = do
    putStrLn "Server Status:"
    putStrLn $ "  Running: " ++ maybe "No" (const "Yes") mTid
    putStrLn $ "  Port: " ++ show (hport cfg)
    putStrLn $ "  URL: http://localhost:" ++ show (hport cfg)
    return mTid

-- ----------------------
-- Proxy logic
-- ----------------------
-- Fetch an external URL using HTTP client
proxyFetch :: String -> IO BL.ByteString
proxyFetch url = do
    req <- NW.parseRequest url
    resp <- NW.httpLBS req
    return $ NW.getResponseBody resp

-- Send the fetched result back to the client
proxyPass :: BL.ByteString -> ServerPart Response
proxyPass result = ok $ toResponse result

-- Proxy endpoint with secret replacement and URL-prefix whitelisting
proxy :: [WhitelistEntry] -> Secrets -> URL -> ServerPart Response
proxy whitelist secrets url =
    case interpolate url secrets of
        Left err -> badRequest $ toResponse ("Secret replacement error: " ++ err)
        Right fixedUrl
            | isWhitelisted whitelist fixedUrl -> do
                result <- liftIO $ proxyFetch (unpack fixedUrl)
                proxyPass result
            | otherwise -> forbidden $ toResponse "Proxy URL is not whitelisted"

isWhitelisted :: [WhitelistEntry] -> URL -> Bool
isWhitelisted whitelist url = any matches whitelist
  where
    matches (ExactURL allowed) = url == allowed
    matches (URLPattern prefix) = prefix `T.isPrefixOf` url
