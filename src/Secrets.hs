
module Secrets where

import qualified Data.Map.Strict as M
import Data.Text (Text, pack, unpack)
import System.Environment (lookupEnv)
import Text.Parsec (parse)
import Parsers.Configuration

-- ----------------------
-- Check secret type
-- ----------------------
checkSecret :: Config -> Bool
checkSecret cfg =  case secrets cfg of
    SecretFile _ -> not (production cfg)
    SecretEnvironment _ -> production cfg
    NoSecrets -> True

-- ----------------------
-- Load according to source
-- ----------------------
loadSecrets :: SecretSource -> IO (Either String Secrets)
loadSecrets source =
    case source of
        NoSecrets              -> return $ Right M.empty
        SecretFile path        -> loadFileSecrets path
        SecretEnvironment keys -> loadEnvSecrets keys

-- ----------------------
-- Load secrets from file
-- ----------------------
loadFileSecrets :: FilePath -> IO (Either String Secrets)
loadFileSecrets path = do
    contents <- readFile path
    return $ either (Left . show) Right
        (parse parseFileSecrets path contents)

-- ----------------------
-- Load secrets from environment
-- ----------------------
loadEnvSecrets :: [Text] -> IO (Either String Secrets)
loadEnvSecrets keys = do
    entries <- mapM loadSecret keys
    return $ M.fromList <$> sequence entries
  where
    loadSecret key = do
        value <- lookupEnv (unpack key)
        return $ case value of
            Just v  -> Right (key, pack v)
            Nothing -> Left $ "Missing environment variable: " ++ unpack key

-- ----------------------
-- Replace placeholders with secrets
-- ----------------------
interpolate :: Key -> Secrets -> Either String URL
interpolate input secrets = do
    parts <- parsePlaceholders secrets input
    mconcat <$> sequenceA parts

