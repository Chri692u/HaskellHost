module Parsers.Configuration where

import Data.Text (Text, pack, unpack)
import Data.List (elemIndices, dropWhileEnd)
import Text.Parsec
import Text.Parsec.String (Parser)
import qualified Parsers.Tokens as T
import qualified Data.Map.Strict as M

-- ----------------------
-- Types
-- ----------------------
type Key = Text
type Secret = Text
type URL = Text
type Secrets = M.Map Key Secret

data SecretSource
    = NoSecrets
    | SecretFile FilePath
    | SecretEnvironment [Text]
    deriving (Show, Eq)

data WhitelistEntry
    = ExactURL URL
    | URLPattern URL
    deriving (Show, Eq)

data RateLimitConfig = RateLimitConfig
    { maxRequests  :: Int
    , windowSeconds :: Int
    } deriving (Show, Eq)

data ConfigField
    = FInitialize (Maybe FilePath)
    | FPort Int
    | FFolder FilePath
    | FProduction Bool
    | FWhitelist [WhitelistEntry]
    | FSecrets SecretSource
    | FRateLimit (Maybe RateLimitConfig)

data Config = Config
    { initialize :: Maybe FilePath
    , hport      :: Int
    , folder     :: FilePath
    , production :: Bool
    , whitelist  :: [WhitelistEntry]
    , secrets    :: SecretSource
    , rateLimit  :: Maybe RateLimitConfig
    } deriving (Show, Eq)

-- ----------------------
-- Public API
-- ----------------------
parseConfigFile :: FilePath -> IO (Either ParseError Config)
parseConfigFile filePath = do
    contents <- readFile filePath
    return $ parse parseConfig filePath contents

-- ----------------------
-- Top-level parsers
-- ----------------------
parseConfig :: Parser Config
parseConfig = do
    T.spaceConsumer
    fields <- many (parseField)
    eof
    buildConfig fields

parseField :: Parser ConfigField
parseField = choice
    [ try (FInitialize <$> parseInitialize)
    , try (FPort <$> parsePort)
    , try (FFolder <$> parseFolder)
    , try (FProduction <$> parseProduction)
    , try (FWhitelist <$> parseWhitelist)
    , try (FSecrets <$> parseSecrets)
    , try (FRateLimit <$> parseRateLimit)
    ]


optionalField :: ([ConfigField] -> [a]) -> a -> [ConfigField] -> Parser a
optionalField parser def fields =
    case parser fields of
        []  -> return def
        [x] -> return x
        _   -> parserFail "Duplicate configuration field"

requiredField :: ([ConfigField] -> [a]) -> [ConfigField] -> Parser a
requiredField parser fields =
    case parser fields of
        []  -> parserFail "Missing required configuration field"
        [x] -> return x
        _   -> parserFail "Duplicate configuration field"

buildConfig :: [ConfigField] -> Parser Config
buildConfig fields = do
    initScript <- optionalField getInitialize Nothing fields
    port       <- optionalField getPort 8080 fields
    website    <- requiredField getFolder fields
    prod       <- optionalField getProduction False fields
    urls       <- optionalField getWhitelist [] fields
    secretSrc  <- requiredField getSecrets fields
    rate       <- optionalField getRateLimit Nothing fields
    return Config
        { initialize = initScript
        , hport = port
        , folder = website
        , production = prod
        , whitelist = urls
        , secrets = secretSrc
        , rateLimit = rate
        }

-- ----------------------
-- Config parsers
-- ----------------------
parseInitialize :: Parser (Maybe FilePath)
parseInitialize = do
    T.symbol "initialize"
    T.symbol "="
    try (Just <$> T.stringLiteral) <|> (Nothing <$ T.booleanFalse)

parsePort :: Parser Int
parsePort = do
    T.symbol "port"
    T.symbol "="
    T.integer

parseFolder :: Parser FilePath
parseFolder = do
    T.symbol "folder"
    T.symbol "="
    T.stringLiteral

parseProduction :: Parser Bool
parseProduction = do
    T.symbol "production"
    T.symbol "="
    T.boolean

parseWhitelist :: Parser [WhitelistEntry]
parseWhitelist = do
    T.symbol "whitelist"
    T.symbol "="
    T.brackets $ sepBy parseEntry (T.symbol ",")

parseEntry :: Parser WhitelistEntry
parseEntry = do
        url <- T.stringLiteral
        case elemIndices '*' url of
            [] -> return $ ExactURL (pack url)
            [i] | i == length url - 1 -> do
                let url' = dropWhileEnd (== '*') url
                return $ URLPattern (pack url')
            _ -> parserFail "Whitelist wildcard (*) must appear exactly once at the end of the URL"

parseSecrets :: Parser SecretSource
parseSecrets = do
    T.symbol "secrets"
    T.symbol "="
    choice
        [ NoSecrets <$ T.symbol "NONE"
        , parseFile
        , parseEnvironment
        ]

parseFile :: Parser SecretSource
parseFile = do
    T.symbol "file"
    SecretFile <$> T.stringLiteral

parseEnvironment :: Parser SecretSource
parseEnvironment = do
    T.symbol "env"
    SecretEnvironment . map pack <$>
        T.brackets (T.stringLiteral `sepBy` T.symbol ",")

parseRateLimit :: Parser (Maybe RateLimitConfig)
parseRateLimit = do
    T.symbol "rate-limit"
    T.symbol "="
    Just <$> T.braces (do
        T.symbol "requests"
        T.symbol "="
        requests <- T.integer
        T.symbol ","
        T.symbol "window"
        T.symbol "="
        window <- T.integer
        return RateLimitConfig
            { maxRequests = requests
            , windowSeconds = window
            })

-- ----------------------
-- Secrets parser
-- ----------------------
parseFileSecrets :: Parser Secrets
parseFileSecrets = do
    T.spaceConsumer
    entries <- many (try parseSecretLine <* T.spaceConsumer)
    eof
    return $ M.fromList entries

parseSecretLine :: Parser (Key, Secret)
parseSecretLine = do
    T.spaceConsumer
    key <- pack <$> many1 (noneOf "= \t\r\n#")
    T.symbol "="
    value <- pack <$> many (noneOf "\r\n")
    return (key, value)

-- ----------------------
-- Placeholder parser
-- ----------------------

parsePlaceholders :: Secrets -> Key -> Either String [Either String Secret]
parsePlaceholders secrets input =
    case parse (placeholdersParser secrets <* eof) "" (unpack input) of
        Left err    -> Left $ "Parse error: " ++ show err
        Right parts -> Right parts

placeholdersParser :: Secrets -> Parser [Either String Secret]
placeholdersParser secrets =
    many (try (parsePlaceholder secrets) <|> parseNormal)

parsePlaceholder :: Secrets -> Parser (Either String Secret)
parsePlaceholder secrets = do
    _ <- string "${"
    key <- many1 (noneOf "}\r\n")
    _ <- char '}'
    return $ case M.lookup (pack key) secrets of
        Just val -> Right val
        Nothing  -> Left ("Missing key: " ++ key)

parseNormal :: Parser (Either String Secret)
parseNormal = do
    chars <- many1 $ try $ do
        notFollowedBy (try (string "${"))
        anyChar
    return $ Right (pack chars)

-- ----------------------
-- Getters for ConfigField
-- ----------------------
getInitialize :: [ConfigField] -> [Maybe FilePath]
getInitialize xs = [v | FInitialize v <- xs]

getPort :: [ConfigField] -> [Int]
getPort xs = [v | FPort v <- xs]

getFolder :: [ConfigField] -> [FilePath]
getFolder xs = [v | FFolder v <- xs]

getProduction :: [ConfigField] -> [Bool]
getProduction xs = [v | FProduction v <- xs]

getWhitelist :: [ConfigField] -> [[WhitelistEntry]]
getWhitelist xs = [v | FWhitelist v <- xs]

getSecrets :: [ConfigField] -> [SecretSource]
getSecrets xs = [v | FSecrets v <- xs]

getRateLimit :: [ConfigField] -> [Maybe RateLimitConfig]
getRateLimit xs = [v | FRateLimit v <- xs]