
module Server.Commands where

import Control.Concurrent
import Happstack.Server
import Server.Context
import Server.Networking


-- ----------------------
-- Server CLI commands
-- ----------------------

-- Forks the server in a new thread
startServer :: ServerContext -> IO ThreadId
startServer context = do
    let router = createRouter context
    forkIO $ simpleHTTP (happstackConf context) router


-- Start server only if it's not already running
startServerIfNotRunning :: Maybe ThreadId -> ServerContext -> IO (Maybe ThreadId, ServerContext)
startServerIfNotRunning tid@(Just _) context = do
    putStrLn "Server is already running."
    return (tid, context)
startServerIfNotRunning Nothing context = do
    tid <- startServer context
    putStrLn $ "Server started on port " ++ show (port (happstackConf context))
    return (Just tid, context)


-- Start server on a specific port if not running
startServerWithPort :: Maybe ThreadId -> ServerContext -> String -> IO (Maybe ThreadId, ServerContext)
startServerWithPort tid@(Just _) context _ = do
    putStrLn "Server is already running."
    return (tid, context)
startServerWithPort Nothing context portStr =
    case reads portStr of
        [(p, "")] -> do
            let newContext = withPort p context
            tid <- startServer newContext
            putStrLn $ "Server started on port " ++ show p
            return (Just tid, newContext)
        _ -> do
            putStrLn "Invalid port number."
            return (Nothing, context)


-- Stop server if running
stopServer :: Maybe ThreadId -> ServerContext -> IO (Maybe ThreadId, ServerContext)
stopServer Nothing context = do
    putStrLn "Server is not running."
    return (Nothing, context)
stopServer (Just tid) context = do
    killThread tid
    putStrLn "Server stopped."
    return (Nothing, context)


-- Restart server
restartServer :: Maybe ThreadId -> ServerContext -> String -> IO (Maybe ThreadId, ServerContext)
restartServer mTid context portStr = do
    _ <- stopServer mTid context
    case reads portStr of
        [(p, "")] -> do
            let newContext = withPort p context
            tid <- startServer newContext
            putStrLn $ "Server restarted on port " ++ show p
            return (Just tid, newContext)
        _ -> do
            putStrLn "Invalid port number. Restarting on the current port."
            tid <- startServer context
            putStrLn $ "Server restarted on port "
                ++ show (port (happstackConf context))
            return (Just tid, context)


-- Print server status
serverStatus :: Maybe ThreadId -> ServerContext -> IO (Maybe ThreadId, ServerContext)
serverStatus mTid context = do
    putStrLn "Server Status:"
    putStrLn $ "  Running: " ++ maybe "No" (const "Yes") mTid
    putStrLn $ "  Port: " ++ show (port (happstackConf context))
    putStrLn $
        "  URL: http://localhost:"
        ++ show (port (happstackConf context))
    return (mTid, context)
