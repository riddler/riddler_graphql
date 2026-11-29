# The test host and access modules the package configuration names.
Code.require_file("support/journey_host.ex", __DIR__)

# The fixture host schema is compiled here, not through `elixirc_paths`, so
# that a package type whose name collides with one of the host's own fails a
# named test (RiddlerGraphQL.FixtureHostSchemaTest) rather than the compile
# of the whole suite.
fixture_compile =
  try do
    Code.require_file("support/fixture_host_schema.ex", __DIR__)
    :ok
  rescue
    error -> {:error, Exception.message(error)}
  end

:persistent_term.put({RiddlerGraphQL.Test, :fixture_compile}, fixture_compile)

ExUnit.start()
