
module Server.Networking where

import Happstack.Server
import Happstack.Server.RqData (look)
import Control.Monad (msum)
import System.FilePath ((</>))
import Data.Text (pack)
import Server.Context
import Server.Proxy


-- ----------------------
-- Serve files with cache disabled
-- ----------------------
noCache :: ServerPart Response -> ServerPart Response
noCache sp = do
    r <- sp
    ok $ addHeader "Cache-Control" "no-store, no-cache, must-revalidate, max-age=0" r


-- ----------------------
-- Serve files with cache enabled
-- ----------------------
withCache :: ServerPart Response -> ServerPart Response
withCache sp = do
    r <- sp
    ok $ addHeader "Cache-Control" "public, max-age=3600" r


-- ----------------------
-- Build router for the server
-- ----------------------
createRouter :: ServerContext -> ServerPart Response
createRouter context = msum
    [ dir "api" $ dir "proxy" $ do
          url <- look "url"
          proxy (rateLimiter context)
                (whitelist context, secrets context, pack url)

    , if productionMode context
        then withCache staticFiles
        else noCache staticFiles

    , if productionMode context
        then withCache indexHtml
        else noCache indexHtml
    ]
    where
        staticFiles =
            serveDirectory EnableBrowsing ["index.html"] (staticFolder context)

        indexHtml =
            serveFile (asContentType "text/html")
                (staticFolder context </> "index.html")