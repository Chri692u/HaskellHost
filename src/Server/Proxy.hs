module Server.Proxy where

import Happstack.Server
import Control.Monad.IO.Class
import Data.Text (pack, unpack)
import qualified Data.Text as T
import qualified Network.HTTP.Simple as NW
import qualified Data.ByteString.Lazy as BL
import Parsers.Configuration
import Secrets

-- ----------------------
-- Proxy logic
-- ----------------------
-- Fetch an external URL using HTTP client
proxyFetch :: String -> IO BL.ByteString
proxyFetch url = do
    req <- NW.parseRequest url
    resp <- NW.httpLBS req
    return $ NW.getResponseBody resp

-- Send the fetched result back to the client
proxyPass :: BL.ByteString -> ServerPart Response
proxyPass result = ok $ toResponse result

-- Proxy endpoint with secret replacement and URL-prefix whitelisting
proxy :: [WhitelistEntry] -> Secrets -> URL -> ServerPart Response
proxy whitelist secrets url =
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

-- ----------------------
-- Rate-limiting logic (if you do more proxy for http, implement rate-limiting elsewhere)
-- ----------------------
-- NB. To counter reverse proxy forwards, we need to check the X-forwarded-For header:
-- forwardedFor <- getHeader "X-Forwarded-For" req
