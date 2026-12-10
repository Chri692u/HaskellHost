
module Main where

import Control.Monad (when)

import Parsers.Configuration
import Console
import Scripting
import Secrets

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

                    putStrLn "HaskellHost starting..."
                    putStrLn $
                        "Server running on: http://localhost:"
                        ++ show (hport cfg)

                    start cfg secretValues
