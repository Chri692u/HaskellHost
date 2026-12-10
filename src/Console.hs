
module Console where

import System.Console.Haskeline
import Control.Concurrent (ThreadId)
import Control.Monad.IO.Class
import System.Exit (exitSuccess)
import Server.Context
import Server.Commands

-- ----------------------
-- Run the server on startup
-- ----------------------
start :: ServerContext -> IO ()
start context = do
    tid <- startServer context
    console (Just tid) context

-- ----------------------
-- Console loop
-- ----------------------
console :: Maybe ThreadId -> ServerContext -> IO ()
console mTid context =
    runInputT defaultSettings (loop mTid context)
  where
    loop :: Maybe ThreadId -> ServerContext -> InputT IO ()
    loop mTid context = do
        minput <- getInputLine "> "
        case minput of
            Nothing -> loop mTid context
            Just input -> do
                let trimmed = dropWhile (== ' ') input
                if null trimmed
                    then loop mTid context
                    else do
                        (newTid, newContext) <-
                            handleCommand mTid context trimmed
                        loop newTid newContext

-- ----------------------
-- Command handling
-- ----------------------
handleCommand :: Maybe ThreadId -> ServerContext -> String -> InputT IO (Maybe ThreadId, ServerContext)
handleCommand mTid context input =
    case words input of
        [":stop"] -> liftIO $ stopServer mTid context
        [":start"] -> liftIO $ startServerIfNotRunning mTid context
        [":start", portStr] -> liftIO $ startServerWithPort mTid context portStr
        [":restart"] -> liftIO $ do
            putStrLn "Error: :restart requires a port. Usage: :restart <port>"
            return (mTid, context)
        [":restart", portStr] -> liftIO $ restartServer mTid context portStr
        [":status"] -> liftIO $ serverStatus mTid context
        [":kill"] -> liftIO $ do
            _ <- stopServer mTid context
            putStrLn "HaskellHost shutting down."
            exitSuccess
        [":help"] -> liftIO $ do
            putStrLn "Available commands:"
            putStrLn "  :start            - Starts the server using the current port if not running."
            putStrLn "  :start <port>     - Starts the server on the specified port if not running."
            putStrLn "  :stop             - Stops the server if it is running."
            putStrLn "  :restart <port>   - Restarts the server on the specified port."
            putStrLn "  :status           - Shows the server status and access URL."
            putStrLn "  :kill             - Stops the server and exits the program."
            putStrLn "  :help             - Displays this help message."
            return (mTid, context)
        _ -> liftIO $ do
            putStrLn $
                "Unknown command: " ++ input ++ ". Type :help for commands."
            return (mTid, context)
