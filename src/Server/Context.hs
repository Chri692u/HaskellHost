
module Server.Context where

import qualified Parsers.Configuration as C
import Control.Concurrent.MVar
import Happstack.Server
import Ratelimiting

data ServerContext = ServerContext
    { happstackConf  :: Conf
    , staticFolder   :: FilePath
    , whitelist      :: [C.WhitelistEntry]
    , secrets        :: C.Secrets
    , productionMode :: Bool
    , rateLimiter    :: Maybe (MVar RateLimiter)
    }

createServerContext :: C.Config -> C.Secrets -> IO ServerContext
createServerContext cfg secretValues = do
    limiter <- case newRateLimiter (C.rateLimit cfg) of
        Nothing    -> return Nothing
        Just state -> Just <$> newMVar state

    return ServerContext
        { happstackConf  = nullConf { port = C.hport cfg }
        , staticFolder   = C.folder cfg
        , whitelist      = C.whitelist cfg
        , secrets        = secretValues
        , productionMode = C.production cfg
        , rateLimiter    = limiter
        }

withPort :: Int -> ServerContext -> ServerContext
withPort p context =
    context
        { happstackConf = (happstackConf context) { port = p }
        }
