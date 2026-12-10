module Main where

import Control.Monad (when)
import System.Exit (exitFailure)

import qualified Data.Map.Strict as M
import Data.Text (pack)

import Parsers.Configuration
import Secrets
import Paths_HaskellHost (getDataFileName)

data Test = Test
    { testName :: String
    , testAction :: IO Bool
    }

tests :: IO [Test]
tests = do
    secretsPath <- getDataFileName "test/examples/secrets/secrets.env"

    return
        [ Test "Load file secrets"
            (do
                result <- loadFileSecrets secretsPath
                return $ case result of
                    Right secrets ->
                        M.lookup (pack "GREETING") secrets == Just (pack "Hello")
                    Left _ -> False
            )

        , Test "Load environment secrets"
            (do
                result <- loadEnvSecrets [pack "HASKELL_HOST_TEST"]
                return $ case result of
                    Right secrets ->
                        M.lookup (pack "HASKELL_HOST_TEST") secrets == Just (pack "HHTESTS")
                    Left _ -> False
            )

        , Test "Missing environment variable"
            (do
                result <- loadEnvSecrets [pack "HASKELL_HOST_NONEXISTENT_TEST"]
                return $ either (const True) (const False) result
            )

        , Test "Load no secrets"
            (do
                result <- loadSecrets NoSecrets
                return $ result == Right M.empty
            )

        , Test "Load secrets from file source"
            (do
                result <- loadSecrets (SecretFile secretsPath)
                return $ case result of
                    Right secrets ->
                        M.lookup (pack "TARGET") secrets == Just (pack "World")
                    Left _ -> False
            )

        , Test "Load secrets from environment source"
            (do
                result <- loadSecrets (SecretEnvironment [pack "HASKELL_HOST_TEST"])
                return $ case result of
                    Right secrets ->
                        M.lookup (pack "HASKELL_HOST_TEST") secrets == Just (pack "HHTESTS")
                    Left _ -> False
            )

        , Test "Interpolate secret"
            (do
                result <- loadFileSecrets secretsPath
                return $ case result of
                    Right secrets ->
                        interpolate (pack "Hello ${TARGET}!") secrets
                            == Right (pack "Hello World!")
                    Left _ -> False
            )

        , Test "Missing placeholder"
            (do
                result <- loadFileSecrets secretsPath
                return $ case result of
                    Right secrets ->
                        case interpolate (pack "${UNKNOWN}") secrets of
                            Left _ -> True
                            Right _ -> False
                    Left _ -> False
            )

        , Test "Preserve literal dollar signs"
            (return $
                interpolate (pack "Price: $100") M.empty
                    == Right (pack "Price: $100")
            )
        ]

runTest :: Test -> IO Bool
runTest test = do
    result <- testAction test
    putStrLn $ (if result then "[PASS] " else "[FAIL] ") ++ testName test
    return result

main :: IO ()
main = do
    testList <- tests
    results <- mapM runTest testList

    let failures = length (filter not results)

    putStrLn $ "\n" ++ show (length results - failures)
        ++ "/" ++ show (length results) ++ " tests passed."

    when (failures > 0) exitFailure
