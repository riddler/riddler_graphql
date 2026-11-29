defmodule RiddlerGraphQL.ConfigTest do
  use ExUnit.Case, async: true

  alias RiddlerGraphQL.Config

  # Mutation: answer `module` for any value in module!/2's first clause;
  # the row goes red on a nil passing.
  test "a missing module stops the read with a message naming its key" do
    for missing <- [nil, false, true, "RiddlerGraphQL.Test.Host"] do
      assert_raise ArgumentError, ~r/no :access module configured/, fn ->
        Config.module!(:access, missing)
      end
    end

    assert_raise ArgumentError,
                 ~r/no :host module configured.*config :riddler_graphql, host:/,
                 fn ->
                   Config.module!(:host, nil)
                 end
  end

  # Mutation: answer `nil` from module!/2's first clause; the row goes red.
  test "a configured module is answered as it is" do
    assert Config.module!(:host, RiddlerGraphQL.Test.Host) == RiddlerGraphQL.Test.Host
  end

  # The resolvers read each module through module!/2 in their module body,
  # so a host that names none fails its own compile there. This compiles a
  # module that reads a key no configuration sets, the same way.
  # Mutation: answer `module` for any value in module!/2's first clause;
  # the row goes red on the module compiling.
  test "a module body that reads an unset key through module!/2 does not compile" do
    source = """
    defmodule RiddlerGraphQL.ConfigTest.Unconfigured do
      @host RiddlerGraphQL.Config.module!(
              :host,
              Application.compile_env(:riddler_graphql, :unset_for_this_test)
            )
      def host, do: @host
    end
    """

    assert_raise ArgumentError, ~r/no :host module configured/, fn ->
      Code.compile_string(source)
    end
  end
end
