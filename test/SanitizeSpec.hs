
module Main where

import Control.Monad (when)
import System.Exit (exitFailure)
import System.FilePath (normalise)

import Parsers.Configuration
import Parsers.Sanitize
import Scripting
import Paths_HaskellHost (getDataFileName)

data Test = Test
    { testName :: String
    , testAction :: IO Bool
    }

tests :: [Test]
tests =
    [ Test "Valid port"
        (return $ sanitizePort 8080 == Right 8080)

    , Test "Port too low"
        (return $ either (const True) (const False) (sanitizePort 0))

    , Test "Port too high"
        (return $ either (const True) (const False) (sanitizePort 65536))

    , Test "No rate limit"
        (return $ sanitizeRateLimit Nothing == Right Nothing)

    , Test "Valid rate limit"
        (return $ sanitizeRateLimit (Just (RateLimitConfig 100 60))
            == Right (Just (RateLimitConfig 100 60)))

    , Test "Invalid request count"
        (return $ either (const True) (const False)
            (sanitizeRateLimit (Just (RateLimitConfig 0 60))))

    , Test "Invalid window"
        (return $ either (const True) (const False)
            (sanitizeRateLimit (Just (RateLimitConfig 100 0))))

    , Test "Empty path"
        (return $ either (const True) (const False)
            (checkPath ""))

    , Test "Path normalization"
        (return $ checkPath "./test/../test"
            == Right (normalise "./test/../test"))

    , Test "Valid folder"
        (do
            path <- getDataFileName "test/examples/folders/html"
            result <- sanitizeFolder path
            return $ result == Right (normalise path)
        )

    , Test "File rejected as folder"
        (do
            path <- getDataFileName "test/examples/folders/not_a_folder.txt"
            result <- sanitizeFolder path
            return $ either (const True) (const False) result
        )

    , Test "Nonexistent folder"
        (do
            path <- getDataFileName "test/examples/folders/nonexistent"
            result <- sanitizeFolder path
            return $ either (const True) (const False) result
        )

    , Test "No initialization script"
        (do
            result <- sanitizeInitialize Nothing
            return $ result == Right Nothing
        )

    , Test "Executable initialization script"
    (do
        path <- getDataFileName "test/examples/scripts/executable.sh"
        result <- sanitizeInitialize (Just path)
        case result of
            Left _ -> do
                putStrLn "Executable script test failed: Script is not executable, did you give it execute permissions?"
                return False
            Right (Just path) -> do
                return $ result == Right (Just (normalise path))
    )

    , Test "Non-executable initialization script"
        (do
            path <- getDataFileName "test/examples/scripts/non-executable.sh"
            result <- sanitizeInitialize (Just path)
            return $ either (const True) (const False) result
        )
    ]

runTest :: Test -> IO Bool
runTest test = do
    result <- testAction test
    putStrLn $ (if result then "[PASS] " else "[FAIL] ") ++ testName test
    return result

main :: IO ()
main = do
    results <- mapM runTest tests

    let failures = length (filter not results)

    putStrLn $ "\n" ++ show (length results - failures)
        ++ "/" ++ show (length results) ++ " tests passed."

    when (failures > 0) exitFailure
