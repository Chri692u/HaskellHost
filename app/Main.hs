
module Main where

import Parsers.Configuration
import Console
import Scripting
import Secrets
import Server.Context (createServerContext)

main :: IO ()
main = do
    mconfig <- parseConfigFile "config.ini"

    case mconfig of
        Left err -> do
            putStrLn "Error parsing config:"
            print err

        Right cfg -> do
            loadedSecrets <- loadSecrets (secrets cfg)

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
