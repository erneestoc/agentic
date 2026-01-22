# Script for populating the database. You can run it as:
#
#     mix run priv/repo/seeds.exs
#
# Inside the script, you can read and write to any of your
# repositories directly:
#
#     Agentic.Repo.insert!(%Agentic.SomeSchema{})
#
# We recommend using the bang functions (`insert!`, `update!`
# and so on) as they will fail if something goes wrong.

# =============================================================================
# Load Seed Files
# =============================================================================

# Test Workflow: Lead Qualification Bot
# Creates a complete test workflow with webhook trigger, condition branching,
# HTTP requests, data transformation, and LLM processing.
Code.require_file("seeds/test_workflow.exs", __DIR__)
