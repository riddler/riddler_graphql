import Config

# The package's own builds only. A host that depends on the package names its
# own host and access modules in its own configuration; this file is not
# read when the package is a dependency.
#
# The package's dev and test builds name the test host and access modules in
# test/support. Only the module names are read at compile time, so a dev
# build that never loads them still compiles.
config :riddler_graphql,
  host: RiddlerGraphQL.Test.Host,
  access: RiddlerGraphQL.Test.Access
