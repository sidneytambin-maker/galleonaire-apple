"""Compile the individually reviewed ledger; never infer categories from keywords."""
import argparse
import collections
import csv
import json
import re
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RESOURCE = ROOT / 'Apple/Sources/GalleonaireCore/Resources/library-bank.json'
TITLES = ["Philosopher's Stone", 'Chamber of Secrets', 'Prisoner of Azkaban',
          'Goblet of Fire', 'Order of the Phoenix', 'Half-Blood Prince', 'Deathly Hallows']
CODES = ['ps', 'cs', 'pa', 'gf', 'op', 'hbp', 'dh']
CATEGORIES = [f'book{i}' for i in range(1, 8)] + ['series', 'movies']


def read(name):
    return json.loads((ROOT / name).read_text(encoding='utf-8-sig'))


def clean(value):
    if isinstance(value, list):
        return [clean(v) for v in value]
    if isinstance(value, dict):
        return {k: clean(v) for k, v in value.items()}
    if not isinstance(value, str):
        return value
    for bad, good in {'â€“': '–', 'â€”': '—', 'â€™': '’', 'â€˜': '‘',
                      'â€œ': '“', 'â€\u009d': '”', 'Ã©': 'é', 'Ã§': 'ç',
                      'Å\u00a0': 'Š', 'Å¾': 'ž', 'Ã¡': 'á'}.items():
        value = value.replace(bad, good)
    return unicodedata.normalize('NFC', value)


def compile_bank(include_premium=True):
    original = read('Reference/library-original-1500.json')['questions']
    assert len(original) == 1500
    patches = read('Reference/library-corrections.json')
    with (ROOT / 'Reference/library-review.csv').open(encoding='utf-8-sig', newline='') as f:
        reviews = list(csv.DictReader(f, delimiter='|'))
    assert [int(r['index']) for r in reviews] == list(range(1, 1501)), 'Incomplete individual review'
    questions, changes = [], []
    for old, review in zip(original, reviews):
        q = clean(old | patches.get(old['id'], {}))
        assert q['id'] == old['id'] and q['level'] == old['level'] and q['difficulty'] == old['difficulty']
        q['libraryCategory'] = review['category']
        assert q['libraryCategory'] in CATEGORIES and review['decision']
        if q['libraryCategory'].startswith('book'):
            i = int(q['libraryCategory'][-1]) - 1
            chapter = review['chapter']
            assert chapter
            q['source'] = f"J. K. Rowling: Harry Potter and the {TITLES[i]}, " + ('epilogue' if chapter == 'Epilogue' else f'chapter {chapter}')
            suffix = 'epilogue' if chapter == 'Epilogue' else CODES[i] + chapter
            q['sourceURL'] = f'https://www.hp-lexicon.org/source/the-harry-potter-novels/{CODES[i]}/{suffix}/'
            # The reviewed chapter above supersedes stale source sentences in legacy explanations.
            q['explanation'] = re.sub(r'\s*See the (?:first|second|third|fourth|fifth|sixth|seventh) book,.*$', '', q['explanation']).strip()
        changed = [key for key in old if old[key] != q.get(key)]
        if changed:
            changes.append({'questionID': q['id'], 'fields': changed, 'decision': review['decision']})
        questions.append(q)
    additions = read('Reference/library-additions.json')
    for addition in additions:
        questions.append(clean({k: v for k, v in addition.items() if k != 'editorialReason'}))
    if include_premium:
        from premium_questions import approved
        premium = [item['question'] for item in approved()]
        questions.extend(premium)
        additions = additions + premium
    ids, facts, prompts = set(), set(), set()
    for q in questions:
        assert q['id'] not in ids and q['factKey'] not in facts, q['id']
        ids.add(q['id']); facts.add(q['factKey'])
        prompt = re.sub(r'\W+', ' ', q['text'].casefold()).strip()
        assert prompt not in prompts, q['id']
        prompts.add(prompt)
        assert len(q['answers']) == len(set(q['answers'])) == 4 and 0 <= q['correctIndex'] < 4
        assert q['source'] and q['explanation'] and q['libraryCategory'] in CATEGORIES
        assert not re.search('[ÃâÅ]', json.dumps(q, ensure_ascii=False)), f"Unrepaired encoding: {q['id']}"
    counts = []
    for category in CATEGORIES:
        pool = [q for q in questions if q['libraryCategory'] == category]
        levels = collections.Counter(q['level'] for q in pool)
        assert all(levels[n] >= 2 for n in range(1, 16)), (category, levels)
        # Disjoint level pools and two candidates per level prove all 15 draws + one Swap.
        counts.append({'category': category, 'original': sum(r['category'] == category for r in reviews),
                       'added': sum(q['libraryCategory'] == category for q in additions),
                       'final': len(pool), 'levels': dict(sorted(levels.items()))})
    bank = {'schemaVersion': 1, 'questions': questions}
    report = {'originalCount': 1500, 'finalCount': len(questions), 'additions': len(additions),
              'replacements': [{'id': original[130]['id'], 'reason': 'Inverse of Hermione-Crookshanks ownership question; replaced with Hogsmeade permission fact at unchanged difficulty.'}],
              'categories': counts, 'changes': changes,
              'editorialNotes': [
                  'All 1500 entries individually reviewed including answers, explanations and source scope; no category was inferred by keyword.',
                  'Whole Series includes cross-book knowledge, series bibliography and official supplementary lore not contained in a single main novel.',
                  'Movies includes the existing Fantastic Beasts film questions; original IDs and difficulty are retained.',
                  'Reviewed 16 same-answer and 335 weighted prompt-similarity candidate pairs. Different characters, properties and events are distinct facts, not automatically duplicates.',
                  'Original bank frozen for reconciliation; existing attempts retain their own content snapshots.',
                  'External reference pages may contain wider-series spoilers; only the selected book content is presented in play.'
              ]}
    return bank, report


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    bank, report = compile_bank()
    content = json.dumps(bank, ensure_ascii=False, indent=2) + '\n'
    from premium_questions import approved
    exam_items = [dict(question=item['question'], subject=item['question']['category'],
                       difficulty=item['examDifficulty'], conflictKeys=[item['question']['factKey']])
                  for item in approved() if item['examDifficulty'] != 'ineligible']
    exam_content = json.dumps({'schemaVersion': 1, 'items': exam_items}, ensure_ascii=False, indent=2) + '\n'
    exam_path = RESOURCE.with_name('exam-additions.json')
    if args.check:
        assert RESOURCE.read_text(encoding='utf-8') == content, 'Compiled library is stale'
        assert exam_path.read_text(encoding='utf-8') == exam_content, 'Compiled exam additions are stale'
    else:
        RESOURCE.write_text(content, encoding='utf-8')
        exam_path.write_text(exam_content, encoding='utf-8')
        (ROOT / 'Reference/library-reconciliation.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f"{report['originalCount']} reviewed originals + {report['additions']} additions = {report['finalCount']} questions; all nine Classic ladders support Swap.")
    for row in report['categories']:
        print(f"{row['category']}: {row['original']} + {row['added']} = {row['final']}")
