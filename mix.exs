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
      releases: releases()
    ]
  end

  defp releases do
    [
      doc_pointers: [
        include_executables_for: [:unix],
        include_erts: true,
        applications: [doc_pointers: :load, runtime_tools: :permanent],
        steps: [:assemble]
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
