defmodule DocPointers.MixProject do
  use Mix.Project

  def project do
    [
      app: :doc_pointers,
      version: "0.1.0",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      # Gate = floor(acceptance line coverage) - 5; CI enforces it via `mix test --cover`.
      test_coverage: [summary: [threshold: 61]],
      deps: deps(),
      # Prebuilt CLI backend: an escript the Rust CLI builds (MIX_ENV=prod)
      # into _build/cli/rel/<source-fingerprint>/ under a lock and runs via the
      # existing `escript` binary. An escript (not a release) because it is a
      # data file: no freshly-written executables get exec'd, which macOS
      # policy checks can stall for minutes per new binary.
      escript: [
        main_module: DocPointers.CLI,
        name: "doc_pointers",
        path: System.get_env("DOC_POINTERS_ESCRIPT_PATH", "_build/cli/doc_pointers"),
        app: nil
      ]
    ]
  end

  def application do
    [
      extra_applications: [:logger, :crypto],
      mod: {DocPointers.Application, []}
    ]
  end

  defp deps do
    [
      {:noizu_mcp, "~> 0.5.0"},
      {:yaml_elixir, "~> 2.11"},
      {:ymlr, "~> 5.0"},
      {:jason, "~> 1.4"},
      {:bandit, "~> 1.6"},
      {:plug, "~> 1.16"}
    ]
  end
end
