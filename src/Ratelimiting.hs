
module Ratelimiting where

import qualified Data.Map.Strict as M
import Data.Map.Strict (Map)
import Data.Time.Clock
import Control.Monad.State.Strict

import Parsers.Configuration

-- ----------------------
-- Types
-- ----------------------

type ClientIP = String

data RateLimitState = RateLimitState
    { requests :: Int
    , windowStart :: UTCTime
    } deriving (Show, Eq)

type RateLimitMap = Map ClientIP RateLimitState

data RateLimiter = RateLimiter
    { limiterMaxRequests :: Int
    , limiterWindowDuration :: NominalDiffTime
    , clients :: RateLimitMap
    } deriving (Show)

data RateLimitResult
    = Allowed
    | Rejected
    deriving (Show, Eq)

-- ----------------------
-- Initialization
-- ----------------------
newRateLimiter :: Maybe RateLimitConfig -> Maybe RateLimiter
newRateLimiter Nothing = Nothing
newRateLimiter (Just config) = Just RateLimiter
    { limiterMaxRequests = maxRequests config
    , limiterWindowDuration = fromIntegral (windowSeconds config)
    , clients = M.empty
    }

-- ----------------------
-- Rate limiting
-- ----------------------
checkRateLimit :: ClientIP -> UTCTime -> State RateLimiter RateLimitResult
checkRateLimit ip now = do
    limiter <- get
    case M.lookup ip (clients limiter) of
        Nothing     -> allowNewClient ip now
        Just client -> checkExistingClient ip now client

-- ----------------------
-- State management
-- ----------------------
allowNewClient :: ClientIP -> UTCTime -> State RateLimiter RateLimitResult
allowNewClient ip now = do
    insertClient ip (RateLimitState 1 now)
    return Allowed

checkExistingClient :: ClientIP -> UTCTime -> RateLimitState -> State RateLimiter RateLimitResult
checkExistingClient ip now client = do
    limiter <- get
    if windowExpired now client limiter
        then resetClientWindow ip now
        else checkActiveWindow ip client limiter

windowExpired :: UTCTime -> RateLimitState -> RateLimiter -> Bool
windowExpired now client limiter =
    diffUTCTime now (windowStart client) >= limiterWindowDuration limiter

resetClientWindow :: ClientIP -> UTCTime -> State RateLimiter RateLimitResult
resetClientWindow ip now = do
    insertClient ip (RateLimitState 1 now)
    return Allowed

checkActiveWindow :: ClientIP -> RateLimitState -> RateLimiter -> State RateLimiter RateLimitResult
checkActiveWindow ip client limiter
    | requests client < limiterMaxRequests limiter = do
        insertClient ip client { requests = requests client + 1 }
        return Allowed
    | otherwise = return Rejected

insertClient :: ClientIP -> RateLimitState -> State RateLimiter ()
insertClient ip client = do
    limiter <- get
    put limiter { clients = M.insert ip client (clients limiter) }
