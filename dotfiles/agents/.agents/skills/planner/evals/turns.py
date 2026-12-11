#!/usr/bin/env python3
"""Read the questions that a subject recorded, and write the next simulated user message. Not a grader."""

import argparse
import json
import re
from pathlib import Path

TURN = re.compile(r"^## Turn (\d+)\s*$", re.M)
FENCE = re.compile(r"```[a-zA-Z]*\s*\n(.*?)\n```", re.S)
STOP = "That covers everything I care about. Write it up."


def split_turns(response):
    """Return (number, text) pairs. A response without turn headings is turn 1."""
    marks = list(TURN.finditer(response))
    if not marks:
        return [(1, response)] if response.strip() else []
    ends = [mark.start() for mark in marks[1:]] + [len(response)]
    return [(int(mark.group(1)), response[mark.end():end]) for mark, end in zip(marks, ends)]


def recorded_questions(text):
    """Return each question of each recorded AskUserQuestion call in a fenced JSON block."""
    found = []
    for block in FENCE.findall(text):
        try:
            data = json.loads(block)
        except json.JSONDecodeError:
            continue
        if not isinstance(data, dict):
            continue
        items = data["questions"] if isinstance(data.get("questions"), list) else [data]
        for item in items:
            if isinstance(item, dict) and isinstance(item.get("question"), str):
                labels = [option.get("label", "") for option in item.get("options", [])
                          if isinstance(option, dict)]
                found.append({"question": item["question"], "options": labels})
    return found


def question_facts(response):
    """Return one entry for each recorded question: its turn, word count, and options."""
    facts = []
    for number, text in split_turns(response):
        for question in recorded_questions(text):
            labels = question["options"]
            facts.append({
                "turn": number,
                "words": len(question["question"].split()),
                "option_count": len(labels),
                "recommended_first": bool(labels) and "(Recommended)" in labels[0],
                "question": question["question"],
            })
    return facts


def next_message(run_dir):
    """Return the next user message for a multi-turn run, or None when the interview ended."""
    run = json.loads((run_dir / "run.json").read_text(encoding="utf-8"))
    response = (Path(run["outputs"]) / "response.md").read_text(encoding="utf-8")
    turns = split_turns(response)
    if not turns:
        raise ValueError("response.md is empty")
    number, last = turns[-1]
    questions = recorded_questions(last)
    if not questions:
        return None
    labels = questions[-1]["options"]
    label = next((label for label in labels if "(Recommended)" in label), labels[0] if labels else "")
    asked = sum(len(recorded_questions(text)) for _, text in turns)
    message = f'User answer: "{label}"'
    if asked >= run["max_questions"]:
        message += f"\n\nUser: {STOP}"
    return (f"{message}\n\nThis is turn {number + 1}. Append it to response.md and actions.md "
            f"under the heading `## Turn {number + 1}`.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run_dir", type=Path, help="a variant directory, such as eval-10-.../with_skill")
    args = parser.parse_args()
    message = next_message(args.run_dir)
    print(message if message is not None else "DONE: the last turn recorded no question.")


if __name__ == "__main__":
    main()
