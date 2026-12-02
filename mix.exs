defmodule RiddlerGraphQL.MixProject do
  use Mix.Project

  @version "0.2.0"
  @source_url "https://github.com/riddler/riddler_graphql"

  def project do
    [
      app: :riddler_graphql,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps(),
      name: "RiddlerGraphQL",
      description:
        "Absinthe types and fields a host imports into its own GraphQL schema to serve Journeys, over what Riddler presents",
      source_url: @source_url,
      docs: docs(),
      package: package(),
      test_coverage: [tool: ExCoveralls],
      dialyzer: [plt_add_apps: [:ex_unit, :mix]],
      preferred_cli_env: [
        coveralls: :test,
        "coveralls.detail": :test,
        "coveralls.html": :test
      ]
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  # The test environment also compiles the schema the committed schema file
  # is printed from; nothing under test/ ships in the package.
  defp elixirc_paths(:test), do: ["lib", "test/support/package_schema.ex"]
  defp elixirc_paths(_env), do: ["lib"]

  defp docs do
    [
      name: "RiddlerGraphQL",
      source_ref: "v#{@version}",
      canonical: "https://hexdocs.pm/riddler_graphql",
      source_url: @source_url,
      main: "readme",
      # The README is the front page and the CHANGELOG sits beside it, both
      # ungrouped at the top of the sidebar. Every guide is grouped under
      # "How-to guides". A group is added with its first page, never empty.
      # The decision records under docs/adr are a record for contributors,
      # not pages for a reader of the package: they are not extras, and the
      # README links them on GitHub by absolute URL.
      extras: [
        "README.md",
        "CHANGELOG.md",
        "docs/guides/add-journeys-to-your-schema.md",
        "docs/guides/poll-a-waiting-journey.md",
        "docs/guides/keep-a-secret-out-of-your-logs.md",
        "docs/guides/handle-an-element-type-you-do-not-know.md"
      ],
      groups_for_extras: [
        "How-to guides": ~r{docs/guides/}
      ],
      # The root module matches none of these on purpose: it is the package's
      # own overview, its configuration and its errors, and belongs above the
      # types.
      groups_for_modules: [
        Types: [~r/^RiddlerGraphQL\.Types\./]
      ],
      skip_undefined_reference_warnings_on: ["CHANGELOG.md"]
    ]
  end

  defp package do
    [
      name: "riddler_graphql",
      licenses: ["MIT"],
      files: ~w(lib mix.exs .formatter.exs README.md LICENSE CHANGELOG.md),
      links: %{
        "GitHub" => @source_url,
        "Changelog" => "#{@source_url}/blob/main/CHANGELOG.md"
      }
    ]
  end

  # Two runtime dependencies and no more. `riddler` presents what a visitor
  # sees at one step of a Journey and `absinthe` is the GraphQL engine the
  # host's own schema already runs on. Nothing in the statifier family, no
  # LiveView package and no HTTP or socket integration is a dependency here
  # and nothing here may become one: a host wires its execution engine to this
  # package, not the reverse.
  defp deps do
    [
      # Runtime
      {:riddler, "~> 0.10"},
      {:absinthe, "~> 1.12"},

      # Dev / test
      {:ex_quality, "~> 0.16", only: :dev, runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:excoveralls, "~> 0.18", only: :test},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false}
    ]
  end
end
