
module Main where

import Control.Monad
import System.Exit
import Control.Monad.State.Strict
import Data.Time.Clock
import Data.Time.Calendar
import qualified Data.Map.Strict as M

import Parsers.Configuration
import Ratelimiting

data Test = Test
    { testName :: String
    , testAction :: IO Bool
    }

-- ----------------------
-- Test data
-- ----------------------

config :: RateLimitConfig
config = RateLimitConfig
    { maxRequests = 3
    , windowSeconds = 60
    }

startTime :: UTCTime
startTime = UTCTime
    (fromGregorian 2026 1 1)
    (secondsToDiffTime 0)

afterSeconds :: Integer -> UTCTime
afterSeconds seconds = addUTCTime (fromIntegral seconds) startTime

-- ----------------------
-- Tests
-- ----------------------

tests :: [Test]
tests =
    [ Test "No rate limit configuration"
        (return $ case newRateLimiter Nothing of
            Nothing -> True
            Just _  -> False
        )

    , Test "Initialize rate limiter"
        (return $ case newRateLimiter (Just config) of
            Just limiter ->
                limiterMaxRequests limiter == 3
                && limiterWindowDuration limiter == 60
                && null (clients limiter)
            Nothing -> False
        )

    , Test "First request is allowed"
        (return $ case newRateLimiter (Just config) of
            Just limiter ->
                let (result, _) = runState
                        (checkRateLimit "127.0.0.1" startTime) limiter
                in result == Allowed
            Nothing -> False
        )

    , Test "Requests within limit are allowed"
        (return $ case newRateLimiter (Just config) of
            Just limiter ->
                let actions = replicateM 3 (checkRateLimit "127.0.0.1" startTime)
                    (results, _) = runState actions limiter
                in results == replicate 3 Allowed
            Nothing -> False
        )

    , Test "Request exceeding limit is rejected"
        (return $ case newRateLimiter (Just config) of
            Just limiter ->
                let actions = replicateM 4 (checkRateLimit "127.0.0.1" startTime)
                    (results, _) = runState actions limiter
                in results == [Allowed, Allowed, Allowed, Rejected]
            Nothing -> False
        )

    , Test "Different IPs have independent limits"
        (return $ case newRateLimiter (Just config) of
            Just limiter ->
                let actions = sequence
                        [ checkRateLimit "127.0.0.1" startTime
                        , checkRateLimit "127.0.0.1" startTime
                        , checkRateLimit "127.0.0.1" startTime
                        , checkRateLimit "127.0.0.2" startTime
                        ]
                    (results, _) = runState actions limiter
                in results == [Allowed, Allowed, Allowed, Allowed]
            Nothing -> False
        )

    , Test "Expired window resets counter"
        (return $ case newRateLimiter (Just config) of
            Just limiter ->
                let actions = sequence
                        [ checkRateLimit "127.0.0.1" startTime
                        , checkRateLimit "127.0.0.1" startTime
                        , checkRateLimit "127.0.0.1" startTime
                        , checkRateLimit "127.0.0.1" (afterSeconds 60)
                        ]
                    (results, _) = runState actions limiter
                in results == replicate 4 Allowed
            Nothing -> False
        )

    , Test "Window does not reset before expiry"
        (return $ case newRateLimiter (Just config) of
            Just limiter ->
                let actions = sequence
                        [ checkRateLimit "127.0.0.1" startTime
                        , checkRateLimit "127.0.0.1" startTime
                        , checkRateLimit "127.0.0.1" startTime
                        , checkRateLimit "127.0.0.1" (afterSeconds 59)
                        ]
                    (results, _) = runState actions limiter
                in results == [Allowed, Allowed, Allowed, Rejected]
            Nothing -> False
        )

    , Test "Rejected requests do not increment counter"
        (return $ case newRateLimiter (Just config) of
            Just limiter ->
                let actions = sequence
                        [ checkRateLimit "127.0.0.1" startTime
                        , checkRateLimit "127.0.0.1" startTime
                        , checkRateLimit "127.0.0.1" startTime
                        , checkRateLimit "127.0.0.1" startTime
                        ]
                    (_, finalState) = runState actions limiter
                in case M.lookup "127.0.0.1" (clients finalState) of
                    Just client -> requests client == 3
                    Nothing -> False
            Nothing -> False
        )
    ]

-- ----------------------
-- Test runner
-- ----------------------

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