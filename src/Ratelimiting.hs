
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

type Clients = Map ClientIP RateLimitState

data RateLimiter = RateLimiter
    { limiterMaxRequests :: Int
    , limiterWindowDuration :: NominalDiffTime
    , clients :: Clients
    } deriving (Show)

data Answer = Allowed | Rejected deriving (Show, Eq)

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
checkLimit :: ClientIP -> UTCTime -> State RateLimiter Answer
checkLimit ip now = do
    limiter <- get
    case M.lookup ip (clients limiter) of
        Nothing     -> newClient ip now
        Just client -> existingClient ip now client

-- ----------------------
-- State management
-- ----------------------
newClient :: ClientIP -> UTCTime -> State RateLimiter Answer
newClient ip now = do
    insertClient ip (RateLimitState 1 now)
    return Allowed

existingClient :: ClientIP -> UTCTime -> RateLimitState -> State RateLimiter Answer
existingClient ip now client = do
    limiter <- get
    if expired now client limiter
        then reset ip now
        else isAllowed ip client limiter

expired :: UTCTime -> RateLimitState -> RateLimiter -> Bool
expired now client limiter =
    diffUTCTime now (windowStart client) >= limiterWindowDuration limiter

reset :: ClientIP -> UTCTime -> State RateLimiter Answer
reset ip now = do
    insertClient ip (RateLimitState 1 now)
    return Allowed

isAllowed :: ClientIP -> RateLimitState -> RateLimiter -> State RateLimiter Answer
isAllowed ip client limiter
    | requests client < limiterMaxRequests limiter = do
        insertClient ip client { requests = requests client + 1 }
        return Allowed
    | otherwise = return Rejected

insertClient :: ClientIP -> RateLimitState -> State RateLimiter ()
insertClient ip client = do
    limiter <- get
    put limiter { clients = M.insert ip client (clients limiter) }
