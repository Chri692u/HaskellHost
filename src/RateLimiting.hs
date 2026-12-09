module Ratelimiting where

nothingYet = undefined

-- NB. To counter reverse proxy forwards, we need to check the X-forwarded-For header:
-- forwardedFor <- getHeader "X-Forwarded-For" req