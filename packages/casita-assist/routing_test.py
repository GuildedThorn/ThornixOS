"""Regression tests for Casita's deterministic workflow routing."""

from __future__ import annotations

import importlib.util
from pathlib import Path
import unittest
from unittest.mock import AsyncMock, patch

import reference


MODULE_PATH = Path(__file__).with_name("routing.py")
SPEC = importlib.util.spec_from_file_location("casita_routing", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
ROUTING = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ROUTING)


class ReferenceTests(unittest.IsolatedAsyncioTestCase):
    def test_voice_routes(self):
        self.assertEqual(reference.request("Read R F C 9 1 1 0."), ("RFC", "9110"))
        self.assertEqual(reference.request("Look up Mars on Wikipedia"), ("Wikipedia", "mars"))
        self.assertEqual(reference.request("Show me a map of Alsip"), ("Map", "alsip"))
        for text in ("Is the wiki online?", "Make a workflow for maps", "RFC ../etc"):
            self.assertIsNone(reference.request(text))

    async def test_map_uses_exact_match_and_bounds(self):
        suggestions = '[{"kind":"path","value":"Alsip, Illinois","path":"Alsip,_Illinois"}]'
        page = '<meta name="geo.position" content="41.67;-87.73">'
        with patch.object(reference, "_read", AsyncMock(side_effect=[suggestions, page])):
            _, center = await reference.lookup(None, "Map", "alsip")
            self.assertEqual(center, [41.67, -87.73])
        with patch.object(reference, "_read", AsyncMock(side_effect=[
            suggestions, page.replace("41.67", "51.67"), suggestions
        ])):
            _, center = await reference.lookup(None, "Map", "alsip")
            self.assertIsNone(center)

    async def test_wiki_skips_notes_and_infobox(self):
        suggestions = '[{"kind":"path","value":"Mars","path":"Mars"}]'
        page = ("<table><p>Ignore this very long infobox before the article.</p></table>"
                "<p><b>Mars</b> is the fourth planet from the Sun.<sup>[1]</sup></p>")
        with patch.object(reference, "_read", AsyncMock(side_effect=[suggestions, page])):
            speech, _ = await reference.lookup(None, "Wikipedia", "mars")
            self.assertEqual(speech, "From offline Wikipedia: Mars is the fourth planet from the Sun.")


class WorkflowRoutingTests(unittest.TestCase):
    def test_creation_phrasings_use_workflow_route(self) -> None:
        prompts = (
            "Make a workflow to give me the NFL football scores for the week",
            "Build me an automation that checks the football scores",
            "Create an n8n workflow for weekly scores",
            "Please draft a work flow that checks ESPN",
            "Set up a voice tool for NFL results",
            "Make me a tool that gets NFL scores",
        )
        for prompt in prompts:
            with self.subTest(prompt=prompt):
                self.assertTrue(ROUTING.is_workflow_request(prompt))

    def test_workflow_queries_and_edits_use_workflow_route(self) -> None:
        prompts = (
            "List the Loom workflows I can access",
            "Inspect the ThornFleetHealth workflow",
            "Edit my model-safe workflow draft",
            "Archive that automation",
        )
        for prompt in prompts:
            with self.subTest(prompt=prompt):
                self.assertTrue(ROUTING.is_workflow_request(prompt))

    def test_unrelated_requests_stay_out_of_workflow_route(self) -> None:
        prompts = (
            "Make the living room warmer",
            "What is the weather outside?",
            "Is Loom online?",
            "Tell me how photosynthesis works",
        )
        for prompt in prompts:
            with self.subTest(prompt=prompt):
                self.assertFalse(ROUTING.is_workflow_request(prompt))

    def test_live_sports_phrasings_use_sports_route(self) -> None:
        prompts = (
            "Give me the NFL scores for this week",
            "When do the Bears play next?",
            "Show me the NBA standings",
            "Who won the Formula One race?",
            "Who won the latest NASCAR Cup race?",
            "Give me the Xfinity Series results",
            "What happened in the Craftsman Truck Series?",
        )
        for prompt in prompts:
            with self.subTest(prompt=prompt):
                self.assertTrue(ROUTING.is_sports_request(prompt))

    def test_unrelated_scores_stay_out_of_sports_route(self) -> None:
        prompts = (
            "What is the SOC risk score?",
            "Is Loom online?",
            "Score this deployment from one to ten",
        )
        for prompt in prompts:
            with self.subTest(prompt=prompt):
                self.assertFalse(ROUTING.is_sports_request(prompt))

    def test_current_news_phrasings_use_news_route(self) -> None:
        prompts = (
            "What are the latest technology headlines?",
            "Give me today's news",
            "What's happening in current events?",
        )
        for prompt in prompts:
            with self.subTest(prompt=prompt):
                self.assertTrue(ROUTING.is_news_request(prompt))

    def test_unrelated_updates_stay_out_of_news_route(self) -> None:
        prompts = (
            "Update the living room lights",
            "What is the weather outside?",
            "Tell me about newspaper printing",
        )
        for prompt in prompts:
            with self.subTest(prompt=prompt):
                self.assertFalse(ROUTING.is_news_request(prompt))

    def test_nascar_phrasings_select_nascar(self) -> None:
        prompts = (
            "NASCAR",
            "latest NASCAR scores",
            "Who won the Cup Series race?",
            "Show me the O'Reilly Auto Parts Series results",
            "Give me the Xfinity race finishers",
            "What happened in the Craftsman Truck race?",
        )
        for prompt in prompts:
            with self.subTest(prompt=prompt):
                self.assertTrue(ROUTING.is_nascar_request(prompt))
                self.assertEqual(
                    ROUTING.workflow_catalog_query(prompt),
                    "nascar",
                )

    def test_other_cup_phrasings_do_not_select_nascar(self) -> None:
        self.assertFalse(ROUTING.is_nascar_request("Stanley Cup standings"))
        self.assertFalse(ROUTING.is_nascar_request("World Cup scores"))

    def test_sports_workflow_search_uses_reviewed_catalogue_term(self) -> None:
        prompts = (
            "NFL",
            "NFL scores for the week",
            "football game scores",
        )
        for prompt in prompts:
            with self.subTest(prompt=prompt):
                self.assertEqual(ROUTING.workflow_catalog_query(prompt), "sports")

    def test_other_workflow_search_terms_are_preserved(self) -> None:
        self.assertEqual(
            ROUTING.workflow_catalog_query("  Weekly   backup reports  "),
            "weekly backup reports",
        )


if __name__ == "__main__":
    unittest.main()
