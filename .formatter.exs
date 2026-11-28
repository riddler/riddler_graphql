# Used by "mix format"
#
# `import_deps: [:absinthe]` keeps the parens off the schema macros (`field`,
# `object`, `arg` and the rest) that Absinthe exports as formatter locals.
[
  import_deps: [:absinthe],
  inputs: ["{mix,.formatter}.exs", "{config,lib,test}/**/*.{ex,exs}"]
]
