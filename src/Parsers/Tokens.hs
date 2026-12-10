module Parsers.Tokens where

import Text.Parsec
import Text.Parsec.String (Parser)
import Control.Monad (void)

-- ----------------------
-- Token parser
-- ----------------------
spaceConsumer :: Parser ()
spaceConsumer = skipMany $
    void space <|> lineComment

lineComment :: Parser ()
lineComment = char '#' *> skipMany (noneOf "\r\n")

-- ----------------------
-- Lexeme and symbols
-- ----------------------
lexeme :: Parser a -> Parser a
lexeme p = p <* spaceConsumer

symbol :: String -> Parser String
symbol = lexeme . string

-- Delimiters
brackets :: Parser a -> Parser a
brackets = between (symbol "[") (symbol "]")

braces :: Parser a -> Parser a
braces = between (symbol "{") (symbol "}")

-- Identifiers
identifier :: Parser String
identifier = lexeme $ do
    first <- letter
    rest <- many (alphaNum <|> char '_')
    return (first : rest)

-- Literals
stringLiteral :: Parser String
stringLiteral = lexeme $
    char '"' *> many stringChar <* char '"'
  where
    stringChar =
        noneOf "\"\\"
        <|> (char '\\' *> escapedChar)

    escapedChar = choice
        [ char '"'  >> return '"'
        , char '\\' >> return '\\'
        , char 'n'  >> return '\n'
        , char 'r'  >> return '\r'
        , char 't'  >> return '\t'
        ]

integer :: Parser Int
integer = lexeme $ do
    n <- many1 digit
    notFollowedBy alphaNum
    return (read n)

boolean :: Parser Bool
boolean = lexeme $
    (try (string "true" <* notFollowedBy alphaNum) >> return True)
    <|>
    (try (string "false" <* notFollowedBy alphaNum) >> return False)

booleanFalse :: Parser Bool
booleanFalse = lexeme $ try (string "false" *> notFollowedBy alphaNum *> return False)