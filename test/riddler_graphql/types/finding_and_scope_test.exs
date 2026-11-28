defmodule RiddlerGraphQL.Types.FindingAndScopeTest.HostSchema do
  @moduledoc false

  # A host's own schema, with its own `Finding`, `Position`, `Scope` and
  # `ScopeInput` beside the imported Journey types, so a name the package
  # took from a common host name would fail to compile here.
  use Absinthe.Schema

  alias RiddlerGraphQL.Types.Scope

  import_types RiddlerGraphQL.Types.Finding
  import_types RiddlerGraphQL.Types.Scope

  object :finding do
    field :reason, :string
  end

  object :position do
    field :offset, :integer
  end

  object :scope do
    field :tenant, :string
  end

  input_object :scope_input do
    field :tenant, :string
  end

  query do
    field :journey_findings, list_of(:journey_finding) do
      resolve fn _parent, _args, %{context: context} -> {:ok, context.findings} end
    end

    field :journey_scope, :journey_scope do
      resolve fn _parent, _args, %{context: context} -> {:ok, context.scope} end
    end

    field :named_scope, :journey_scope do
      arg :scope, non_null(:journey_scope_input)

      resolve fn _parent, %{scope: input}, _resolution ->
        case Scope.to_scope(input) do
          {:ok, scope} -> {:ok, scope}
          {:error, reason} -> {:error, inspect(reason)}
        end
      end
    end

    field :host_finding, :finding do
      arg :scope, :scope_input
      resolve fn _parent, _args, _resolution -> {:ok, %{reason: "host"}} end
    end

    field :host_position, :position do
      resolve fn _parent, _args, _resolution -> {:ok, %{offset: 3}} end
    end

    field :host_scope, :scope do
      resolve fn _parent, _args, _resolution -> {:ok, %{tenant: "branch-library"}} end
    end
  end
end

defmodule RiddlerGraphQL.Types.FindingAndScopeTest do
  use ExUnit.Case, async: true

  alias Riddler.Journey.Scope
  alias Riddler.Screens.Document
  alias RiddlerGraphQL.Types.FindingAndScopeTest.HostSchema

  doctest RiddlerGraphQL.Types.Scope

  @findings_query """
  {
    journeyFindings {
      code message field elementKey authorMessage
      position { line column }
    }
  }
  """

  defp run(document, context \\ %{}) do
    Absinthe.run(document, HostSchema, context: context)
  end

  defp findings(findings) do
    {:ok, %{data: %{"journeyFindings" => answered}} = result} =
      run(@findings_query, %{findings: findings})

    refute Map.has_key?(result, :errors)
    answered
  end

  # A patron-registration screen whose email question carries the author's
  # own text for a format refusal.
  defp registration_document do
    Document.admit(%{
      "schema_version" => 2,
      "id" => "patron_registration",
      "screens" => [
        %{
          "key" => "patron_details",
          "title" => "About you",
          "elements" => [
            %{
              "type" => "text_question",
              "key" => "patron_email",
              "label" => "Email",
              "required" => true,
              "format" => "email",
              "messages" => %{
                "response.format" => "Enter an email address the library can write to."
              }
            }
          ]
        }
      ]
    })
  end

  # The data form of a finding: every key present, spelled as the finding
  # schema spells it (riddler v0.9.0, priv/schemas/finding.schema.json).
  defp data_form(%Riddler.Finding{} = finding) do
    %{
      "code" => finding.code,
      "message" => finding.message,
      "field" => finding.field,
      "element_key" => finding.element_key,
      "position" =>
        finding.position &&
          %{"line" => finding.position.line, "column" => finding.position.column},
      "author_message" => finding.author_message
    }
  end

  describe "JourneyFinding" do
    # Sabotage: resolving element_key from :field turned this red.
    test "resolves code, message, field, elementKey and authorMessage from a response finding" do
      {:error, [finding]} =
        Riddler.Screens.validate_screen(registration_document(), "patron_details", %{
          "responses" => %{"patron_email" => "ada"}
        })

      assert [
               %{
                 "code" => "response.format",
                 "message" => message,
                 "field" => "format",
                 "elementKey" => "patron_email",
                 "authorMessage" => "Enter an email address the library can write to.",
                 "position" => nil
               }
             ] = findings([finding])

      assert message == finding.message
    end

    # Sabotage: resolving position's line from :column turned this red.
    test "resolves position's line and column from a template finding" do
      {:error, [finding]} = Riddler.Template.compile(~s(hi {% include "card" %}))

      assert %{line: 1, column: column} = finding.position

      assert [
               %{
                 "code" => code,
                 "field" => "include",
                 "elementKey" => nil,
                 "authorMessage" => nil,
                 "position" => %{"line" => 1, "column" => ^column}
               }
             ] = findings([finding])

      assert code == finding.code
    end

    # Sabotage: answering "" for a nil key, instead of the nil, turned this red.
    test "answers null for each key riddler's finding leaves null" do
      {:error, [finding]} = Riddler.Journey.decode_submit("patron_details")

      assert [
               %{
                 "code" => "submit.not_an_object",
                 "message" => "the submit is not a JSON object",
                 "field" => nil,
                 "elementKey" => nil,
                 "position" => nil,
                 "authorMessage" => nil
               }
             ] = findings([finding])
    end

    # Sabotage: reading only the atom key of the parent turned this red, every
    # field of the data form answering null.
    test "resolves the six keys from a finding's data form" do
      {:error, [response]} =
        Riddler.Screens.validate_screen(registration_document(), "patron_details", %{
          "responses" => %{"patron_email" => "ada"}
        })

      {:error, [template]} = Riddler.Template.compile(~s(hi {% include "card" %}))

      assert [
               %{
                 "code" => "response.format",
                 "field" => "format",
                 "elementKey" => "patron_email",
                 "authorMessage" => "Enter an email address the library can write to.",
                 "position" => nil
               },
               %{
                 "code" => template_code,
                 "field" => "include",
                 "elementKey" => nil,
                 "position" => %{"line" => 1, "column" => column}
               }
             ] = findings([data_form(response), data_form(template)])

      assert template_code == template.code
      assert column == template.position.column
    end
  end

  describe "the introspected types" do
    # Sabotage: typing code as a nullable String turned this red.
    test "types the finding as riddler's finding schema does" do
      {:ok, %{data: data}} =
        run("""
        {
          finding: __type(name: "JourneyFinding") { fields { name type { kind name ofType { name } } } }
          position: __type(name: "JourneyPosition") { fields { name type { kind name ofType { name } } } }
          scope: __type(name: "JourneyScope") { fields { name type { kind ofType { name } } } }
          input: __type(name: "JourneyScopeInput") { inputFields { name type { kind ofType { name } } } }
        }
        """)

      assert fields(data["finding"]["fields"]) == %{
               "code" => {"NON_NULL", "String"},
               "message" => {"NON_NULL", "String"},
               "field" => {"SCALAR", "String"},
               "elementKey" => {"SCALAR", "String"},
               "position" => {"OBJECT", "JourneyPosition"},
               "authorMessage" => {"SCALAR", "String"}
             }

      assert fields(data["position"]["fields"]) == %{
               "line" => {"NON_NULL", "Int"},
               "column" => {"NON_NULL", "Int"}
             }

      assert fields(data["scope"]["fields"]) == %{
               "kind" => {"NON_NULL", "String"},
               "id" => {"NON_NULL", "String"}
             }

      assert fields(data["input"]["inputFields"]) == %{
               "kind" => {"NON_NULL", "String"},
               "id" => {"NON_NULL", "String"}
             }
    end

    # Sabotage: naming JourneyPosition Position failed this schema's compile.
    test "sit beside the host's own Finding, Position, Scope and ScopeInput" do
      {:ok, %{data: data}} =
        run("""
        {
          hostFinding { reason }
          hostPosition { offset }
          hostScope { tenant }
          f: __type(name: "Finding") { name }
          p: __type(name: "Position") { name }
          s: __type(name: "Scope") { name }
          i: __type(name: "ScopeInput") { name }
        }
        """)

      assert %{
               "hostFinding" => %{"reason" => "host"},
               "hostPosition" => %{"offset" => 3},
               "hostScope" => %{"tenant" => "branch-library"},
               "f" => %{"name" => "Finding"},
               "p" => %{"name" => "Position"},
               "s" => %{"name" => "Scope"},
               "i" => %{"name" => "ScopeInput"}
             } = data
    end
  end

  defp fields(fields) do
    Map.new(fields, fn %{"name" => name, "type" => type} ->
      {name, {type["kind"], type["name"] || get_in(type, ["ofType", "name"])}}
    end)
  end

  describe "JourneyScope" do
    # Sabotage: resolving kind from :id turned this red.
    test "resolves kind and id from a scope" do
      {:ok, scope} = Scope.new("patron", "P-1001")

      assert {:ok, %{data: %{"journeyScope" => %{"kind" => "patron", "id" => "P-1001"}}}} =
               run("{ journeyScope { kind id } }", %{scope: scope})
    end

    # Sabotage: reading only the atom key of the parent turned this red.
    test "resolves kind and id from a scope's data form" do
      {:ok, scope} = Scope.new("branch", "B-12")

      assert {:ok, %{data: %{"journeyScope" => %{"kind" => "branch", "id" => "B-12"}}}} =
               run("{ journeyScope { kind id } }", %{scope: Scope.to_data(scope)})
    end
  end

  describe "to_scope/1" do
    # Sabotage: swapping kind and id in the call to Scope.new/2 turned this red.
    test "converts a JourneyScopeInput argument to the scope Scope.new/2 answers" do
      assert RiddlerGraphQL.Types.Scope.to_scope(%{kind: "branch", id: "B-12"}) ==
               Scope.new("branch", "B-12")

      assert {:ok, %Scope{kind: "branch", id: "B-12"}} =
               RiddlerGraphQL.Types.Scope.to_scope(%{kind: "branch", id: "B-12"})
    end

    # Sabotage: answering {:ok, %Scope{}} without calling Scope.new/2 turned
    # this red on the empty kind and the empty id.
    test "answers the tagged error for a scope Scope.new/2 refuses" do
      for {kind, id} <- [{"", "P-1001"}, {"patron", ""}, {"", ""}] do
        assert Scope.new(kind, id) == {:error, :invalid_scope}

        assert RiddlerGraphQL.Types.Scope.to_scope(%{kind: kind, id: id}) ==
                 {:error, :invalid_scope}
      end
    end

    # Sabotage: the catch-all clause answering {:ok, nil} turned this red.
    test "answers the tagged error for a value that is not the argument map" do
      assert RiddlerGraphQL.Types.Scope.to_scope(%{kind: "patron"}) == {:error, :invalid_scope}
      assert RiddlerGraphQL.Types.Scope.to_scope("patron:P-1001") == {:error, :invalid_scope}
    end

    # Sabotage: answering {:ok, %Scope{}} without calling Scope.new/2 turned
    # this red on the refused scope.
    test "carries a named scope through a field argument, and refuses an empty one" do
      query = """
      query ($scope: JourneyScopeInput!) { namedScope(scope: $scope) { kind id } }
      """

      assert {:ok, %{data: %{"namedScope" => %{"kind" => "patron", "id" => "P-1001"}}}} =
               Absinthe.run(query, HostSchema,
                 variables: %{"scope" => %{"kind" => "patron", "id" => "P-1001"}}
               )

      assert {:ok, %{data: %{"namedScope" => nil}, errors: [%{message: ":invalid_scope"}]}} =
               Absinthe.run(query, HostSchema,
                 variables: %{"scope" => %{"kind" => "patron", "id" => ""}}
               )
    end
  end
end
