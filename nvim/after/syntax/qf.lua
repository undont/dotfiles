-- build lists (features/build.lua) show lines as the build printed them, with
-- no `|`: plain text, with a leading `file:line:col:` or `file(line,col):`
-- position and its error/warning word highlighted. ours are defined after
-- qfFileName, so they win where both match from line start. the outcome is
-- coloured only on the footer: its whole shape, on the last line (`\%$`)
vim.cmd [[
  syn match qfBuildText "^[^|]*$" contains=qfBuildFile,qfBuildFinished,qfBuildExited,qfBuildCancelled
  syn match qfBuildFinished "\%(^run \)\@<=finished\ze at .*, duration [0-9.]\+ s\%$" contained
  syn match qfBuildExited "\%(^run \)\@<=exited with code \d\+\ze at .*, duration [0-9.]\+ s\%$" contained
  syn match qfBuildCancelled "\%(^run \)\@<=cancelled\ze at .*, duration [0-9.]\+ s\%$" contained
  syn match qfBuildFile "^\f\+\ze\%(:\d\+\%(:\d\+\)\=:\|(\d\+,\d\+):\)" contained nextgroup=qfBuildPos
  syn match qfBuildPos "\%(:\d\+\%(:\d\+\)\=\|(\d\+,\d\+)\):" contained nextgroup=qfBuildError,qfBuildWarning skipwhite
  syn match qfBuildError "\%(fatal \)\=error" contained
  syn match qfBuildWarning "warning" contained
  hi def link qfBuildText qfText
  hi def link qfBuildFile qfFileName
  hi def link qfBuildPos qfLineNr
  hi def link qfBuildError DiagnosticError
  hi def link qfBuildWarning DiagnosticWarn
  hi def link qfBuildFinished DiagnosticOk
  hi def link qfBuildExited DiagnosticError
  hi def link qfBuildCancelled DiagnosticWarn
]]
