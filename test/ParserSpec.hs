module Main where

import Control.Monad (when)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, stderr)

import Parsers.Configuration (parseConfigFile)
import Paths_HaskellHost (getDataFileName)

data Test = Test
    { testName :: String
    , testFile :: FilePath
    , shouldParse :: Bool
    }

tests :: [Test]
tests =
    [ Test "Minimal configuration"
        "test/examples/valid/minimal.ini" True

    , Test "Complete configuration"
        "test/examples/valid/complete.ini" True
        
    , Test "Complete configuration without initialize"
        "test/examples/valid/complete_no_init.ini" True

    , Test "Miniamal configuration no secrets"
        "test/examples/valid/no_secrets.ini" True

    , Test "Missing folder"
        "test/examples/invalid/missing_folder.ini" False

    , Test "Missing secrets"
        "test/examples/invalid/missing_secrets.ini" False

    , Test "Invalid wildcard"
        "test/examples/invalid/invalid_wildcard.ini" False

    , Test "Invalid initialize"
        "test/examples/invalid/invalid_initialize.ini" False
    ]

runTest :: Test -> IO Bool
runTest test = do
    path <- getDataFileName (testFile test)
    result <- parseConfigFile path

    let passed = case result of
            Right _ -> shouldParse test
            Left _  -> not (shouldParse test)

    putStrLn $ (if passed then "[PASS] " else "[FAIL] ") ++ testName test

    if passed
        then return True
        else do
            case result of
                Left err -> hPutStrLn stderr (show err)
                Right cfg -> hPutStrLn stderr (show cfg)
            return False

main :: IO ()
main = do
    results <- mapM runTest tests

    let failures = length (filter not results)

    putStrLn $ "\n" ++ show (length results - failures)
        ++ "/" ++ show (length results) ++ " tests passed."

    when (failures > 0) exitFailure