module Scripting where

import System.Process (createProcess, waitForProcess, shell)
import System.Exit (ExitCode(ExitFailure, ExitSuccess))
import System.FilePath (normalise, (</>))

-- ----------------------
-- Runs a script
-- ----------------------
runScript :: String -> IO ()
runScript path = do
  (_, _, _, processHandle) <- createProcess (shell path)
  exitCode <- waitForProcess processHandle
  case exitCode of
      ExitSuccess   -> putStrLn "Shell script executed successfully."
      ExitFailure _ -> putStrLn "Shell script failed."

-- ----------------------
-- Check file path
-- ----------------------
checkPath :: FilePath -> Either String FilePath
checkPath path
    | null path = Left "Path cannot be empty"
    | '\0' `elem` path = Left "Path contains a null byte"
    | otherwise = Right (normalise path)

-- ----------------------
-- Get env variable
-- ----------------------