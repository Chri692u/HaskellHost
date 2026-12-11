
module Main where

import Parsers.Configuration
import Console
import Scripting
import Secrets
import Server.Context (createServerContext)
import Control.Monad

main :: IO ()
main = do
    mconfig <- parseConfigFile "config.ini"
    case mconfig of
        Left err -> do
            putStrLn "Error parsing config:"
            print err
        Right cfg -> do
            loadedSecrets <- loadSecrets (secrets cfg)
            unless (checkSecret cfg) $ do
                putStrLn "Warning: Running in production mode with secrets from file."
                putStrLn "Ensure that the necessary environment variables are set."

            case loadedSecrets of
                Left err -> do
                    putStrLn "Error loading secrets:"
                    putStrLn err
                Right secretValues -> do
                    case initialize cfg of
                        Just script -> do
                            putStrLn "Running initialization script..."
                            runScript script
                        Nothing -> return ()

                    context <- createServerContext cfg secretValues

                    putStrLn "HaskellHost starting..."
                    putStrLn $
                        "Server running on: http://localhost:"
                        ++ show (hport cfg)

                    start context
