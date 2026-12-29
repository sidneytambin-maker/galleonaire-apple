"""Deterministic release reconciliation; editorial decisions are input, never inferred."""
import collections
import json
import random
import re
from pathlib import Path
from build_library_bank import ROOT, compile_bank
from premium_questions import approved, candidates, read, fingerprint


def validate():
    baseline, _ = compile_bank(include_premium=False)
    final, _ = compile_bank()
    old = {q['id']: q for q in baseline['questions']}
    current = {q['id']: q for q in final['questions']}
    assert len(old) == 1522 and all(current[key] == value for key, value in old.items())
    decisions = read('Reference/premium-editorial-review.json')
    drafted, added = candidates(), approved()
    assert set(decisions) == {r['question']['factKey'] for r in drafted}
    assert len(current) == len(old) + len(added)
    rescue = read('Reference/study-rescue-question-baseline.json')
    rescue_keys = set(rescue['newFactKeys'])
    retained = [q for q in final['questions'] if q['factKey'] not in rescue_keys]
    assert len(current) == 2000 and len(rescue_keys) == 32
    assert len(retained) == rescue['count'] == 1968
    assert fingerprint(retained) == rescue['canonicalHash'], 'Build 73 question data changed'
    assert rescue_keys <= {q['factKey'] for q in current.values()}
    assert all(re.fullmatch(r'[a-z0-9]+(?:\.[a-z0-9]+)+', r['question']['factKey']) for r in drafted)
    # This limit is conservative: count prompt, correct answer and explanation,
    # including connective text, against each independent researched web source.
    source_words = collections.Counter()
    for item in added:
        q = item['question']
        source_words[q['sourceURL']] += len(re.findall(r'\b\w+\b', q['text'] + ' ' + q['answers'][q['correctIndex']] + ' ' + q['explanation']))
    assert max(source_words.values()) <= 200
    categories = []
    for category in ['book1', 'book2', 'book3', 'book4', 'book5', 'book6', 'book7', 'series', 'movies']:
        pool = [q for q in current.values() if q['libraryCategory'] == category]
        assert len(pool) >= 200 if category != 'series' else len(pool) == 381
        levels = collections.Counter(q['level'] for q in pool)
        assert all(levels[level] >= 2 for level in range(1, 16))
        categories.append(dict(category=category, before=sum(q['libraryCategory'] == category for q in old.values()),
                               added=sum(r['question']['libraryCategory'] == category for r in added), final=len(pool)))
    supplement = read('Apple/Sources/GalleonaireCore/Resources/exam-additions.json')['items']
    assert {x['question']['id'] for x in supplement} == {x['question']['id'] for x in added if x['examDifficulty'] != 'ineligible'}
    assert all(current[x['question']['id']] == x['question'] for x in supplement)
    original_exams = read('Apple/Sources/GalleonaireCore/Resources/exam-bank.json')
    items = original_exams['items'] + supplement
    assert len({i['question']['id'] for i in items}) == len(items)
    coverage = []
    for subject in ['characters', 'spells', 'potions', 'transformations', 'creatures', 'education', 'history', 'objects', 'competitions', 'films']:
        row = dict(subject=subject)
        for difficulty, count in [('intermediate', 20), ('expert', 50)]:
            pool = [i for i in items if i['subject'] == subject and i['difficulty'] == difficulty]
            keys = [key for i in pool for key in i['conflictKeys']]
            assert len(keys) == len(set(keys)) and len(pool) >= count
            paper = random.Random(1968).sample(pool, count)
            assert len({q['question']['id'] for q in paper}) == count
            for item in paper:
                order = random.Random(item['question']['id']).sample(range(4), 4)
                assert sorted(order) == list(range(4))
            row[difficulty] = len(pool)
        coverage.append(row)
    result = dict(baseline=1522, additions=len(added), final=len(current), unchangedBaseline=True,
                  rescueBaseline=1968, rescueAdditions=32, unchangedBuild73=True,
                  rescueNewIDs=[q['id'] for q in current.values() if q['factKey'] in rescue_keys],
                  categories=categories, examCoverage=coverage,
                  rejected=[key for key, value in decisions.items() if value['decision'] == 'rejected'],
                  newIDs=[r['question']['id'] for r in added],
                  sourceWordMaximum=max(source_words.values()),
                  note='Schema, counts, exclusive banks, ID/fact/prompt uniqueness, approved hashes, baseline preservation, source budgets and full paper construction checked. Semantic and factual review is documented separately; similarity scoring is not proof of uniqueness.')
    return result


if __name__ == '__main__':
    result = validate()
    (ROOT / 'Reference/premium-reconciliation.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(json.dumps({k: v for k, v in result.items() if k != 'newIDs'}, indent=2))
