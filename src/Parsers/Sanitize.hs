module Parsers.Sanitize where

import Parsers.Configuration
import System.Directory (doesFileExist, doesDirectoryExist, getPermissions, executable)
import System.FilePath (normalise, (</>))

sanitizePort :: Int -> Either String Int
sanitizePort port
    | port >= 1 && port <= 65535 = Right port
    | otherwise = Left "Port must be between 1 and 65535"

sanitizeRateLimit :: RateLimitConfig -> Either String RateLimitConfig
sanitizeRateLimit config
    | maxRequests config <= 0 = Left "Maximum requests must be positive"
    | windowSeconds config <= 0 = Left "Rate limit window must be positive"
    | otherwise = Right config
    
sanitizeFolder :: FilePath -> IO (Either String FilePath)
sanitizeFolder path = do
    let dir = normalise path
    sanitized <- pure (sanitizePath path)
    case sanitized of
        Left err -> pure (Left err)
        Right _ -> do
            isDir <- doesDirectoryExist dir
            hasIndex <- doesFileExist (dir </> "index.html")
            pure $ if not isDir
                then Left "Folder does not exist or is not a directory"
                else if not hasIndex
                    then Left "Folder must contain an index.html file"
                    else Right dir

sanitizeInitialize :: Maybe FilePath -> IO (Either String (Maybe FilePath))
sanitizeInitialize Nothing = pure $ Right Nothing
sanitizeInitialize (Just path) = do
    let result = sanitizePath path
    case result of
        Left err -> pure $ Left err
        Right script -> do
            exists <- doesFileExist script
            permissions <- getPermissions script
            pure $ case (exists, executable permissions) of
                (False, _) -> Left "Initialization script does not exist"
                (_, False) -> Left "Initialization script is not executable"
                _ -> Right (Just script)

sanitizePath :: FilePath -> Either String FilePath
sanitizePath path
    | null path = Left "Path cannot be empty"
    | '\0' `elem` path = Left "Path contains a null byte"
    | otherwise = Right (normalise path)
