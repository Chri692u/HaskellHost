module Server.Proxy where

import Happstack.Server
import Control.Monad.IO.Class
import Data.Text (pack, unpack)
import Control.Concurrent.MVar
import Control.Monad.State.Strict
import Data.Time.Clock
import Data.List (dropWhileEnd)
import Data.Char (isSpace)
import qualified Data.Text as T
import qualified Network.HTTP.Simple as NW
import qualified Data.ByteString.Lazy as BL
import qualified Data.ByteString.Char8 as BS8
import Parsers.Configuration
import Secrets
import Ratelimiting

type ProxyMessage = ([WhitelistEntry], Secrets, URL)
-- ----------------------
-- Proxy logic
-- ----------------------
-- Proxy endpoint with secret replacement and URL-prefix whitelisting
performProxy :: ProxyMessage -> ServerPart Response
performProxy (whitelist, secrets, url) =
    case interpolate url secrets of
        Left err -> badRequest $ toResponse ("Secret replacement error: " ++ err)
        Right fixedUrl
            | isWhitelisted whitelist fixedUrl -> do
                result <- liftIO $ proxyFetch (unpack fixedUrl)
                proxyPass result
            | otherwise -> forbidden $ toResponse "Proxy URL is not whitelisted"

-- Check if the URL is whitelisted
isWhitelisted :: [WhitelistEntry] -> URL -> Bool
isWhitelisted whitelist url = any matches whitelist
  where
    matches (ExactURL allowed) = url == allowed
    matches (URLPattern prefix) = prefix `T.isPrefixOf` url

-- Fetch an external URL using HTTP client
proxyFetch :: String -> IO BL.ByteString
proxyFetch url = do
    req <- NW.parseRequest url
    resp <- NW.httpLBS req
    return $ NW.getResponseBody resp

-- Send the fetched result back to the client
proxyPass :: BL.ByteString -> ServerPart Response
proxyPass result = ok $ toResponse result

-- ----------------------
-- Rate-limiting logic (if you do more proxy for http, implement rate-limiting elsewhere)
-- ----------------------
proxy :: Maybe (MVar RateLimiter) -> ProxyMessage -> ServerPart Response
proxy limiter (whitelist, secrets, url) = do
    clientIP <- getClientIP
    result <- liftIO $ handleRateLimit limiter clientIP

    case result of
        Allowed ->
            performProxy (whitelist, secrets, url)
        Rejected -> do
            setResponseCode 429
            ok $ toResponse "Rate limit exceeded. Please try again later."

handleRateLimit :: Maybe (MVar RateLimiter) -> ClientIP -> IO Answer
handleRateLimit Nothing _ = return Allowed
handleRateLimit (Just limiter) ip =
    modifyMVar limiter $ \state -> do
        now <- getCurrentTime
        let (result, newState) = runState (checkLimit ip now) state
        return (newState, result)

getClientIP :: ServerPart ClientIP
getClientIP = do
    forwarded <- getForward
    maybe checkForward return forwarded

getForward :: ServerPart (Maybe ClientIP)
getForward = do
    req <- askRq
    let header = getHeader "X-Forwarded-For" req
    return $ extractForwardedIP . BS8.unpack <$> header

checkForward :: ServerPart ClientIP
checkForward = do
    fst . rqPeer <$> askRq

extractForwardedIP :: String -> ClientIP
extractForwardedIP = trim . takeWhile (/= ',')

trim :: String -> String
trim = dropWhile isSpace . dropWhileEnd isSpace