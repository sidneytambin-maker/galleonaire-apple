"""Compile explicitly reviewed original questions; similarity scores only queue human review."""
import argparse
import collections
import csv
import hashlib
import json
import math
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BOOKS = {
    'cs': ('book2', 'Chamber of Secrets'), 'pa': ('book3', 'Prisoner of Azkaban'),
    'gf': ('book4', 'Goblet of Fire'), 'op': ('book5', 'Order of the Phoenix'),
    'hbp': ('book6', 'Half-Blood Prince'), 'dh': ('book7', 'Deathly Hallows'),
    'movies': ('movies', 'Movies')
}
SUBJECTS = {'characters', 'spells', 'potions', 'transformations', 'creatures',
            'education', 'history', 'objects', 'competitions', 'films'}
EXCLUDED = {'harry', 'potter', 'book', 'novel', 'chapter', 'half', 'blood', 'prince',
            'chamber', 'secrets', 'prisoner', 'azkaban', 'goblet', 'fire', 'order',
            'phoenix', 'deathly', 'hallows', 'philosopher', 'stone', 'film', 'which',
            'what', 'does', 'when', 'where', 'with', 'from', 'into', 'that', 'this',
            'their', 'after', 'before', 'about', 'whose', 'during', 'first', 'second',
            'third', 'fourth', 'fifth', 'sixth', 'seventh', 'according', 'the', 'and'}


def read(path, default=None):
    file = ROOT / path
    return json.loads(file.read_text(encoding='utf-8-sig')) if file.exists() else default


def fingerprint(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, ensure_ascii=False).encode()).hexdigest()


def candidates():
    overrides = read('Reference/premium-source-overrides.json', {})
    movie_sources = read('Reference/premium-movie-sources.json', {})
    result = []
    for code, (category, title) in BOOKS.items():
        path = ROOT / f'Reference/premium-{code}-candidates.psv'
        if not path.exists():
            continue
        with path.open(encoding='utf-8-sig', newline='') as file:
            rows = list(csv.DictReader(file, delimiter='|'))
        for row in rows:
            assert None not in row and all(row.values()), (path.name, row)
            assert row['subject'] in SUBJECTS and row['exam'] in {'intermediate', 'expert', 'ineligible'}
            level, chapter = int(row['level']), int(row['chapter'])
            assert 1 <= level <= 15 and (chapter == 0 if code == 'movies' else 1 <= chapter <= 38)
            key = row['factKey']
            assert key.startswith(code + '.')
            identity = hashlib.sha256(key.encode()).hexdigest()[:12]
            answers = [row[k] for k in ['correct', 'wrong1', 'wrong2', 'wrong3']]
            offset = int(identity[:2], 16) % 4
            answers = answers[offset:] + answers[:offset]
            assert len(set(answers)) == 4
            url = f'https://www.hp-lexicon.org/source/the-harry-potter-novels/{code}/{code}{chapter}/'
            source = f'J. K. Rowling: Harry Potter and the {title}, chapter {chapter}'
            if code == 'movies':
                reference = movie_sources[row['source']]
                url, source = reference['url'], reference['title']
                assert row['subject'] == 'films' and url.startswith('https://')
            question = dict(id=f'lib_002_{code}_{identity}', level=level, difficulty=level,
                            category=row['subject'], libraryCategory=category, text=row['text'],
                            answers=answers, correctIndex=answers.index(row['correct']),
                            explanation=row['explanation'],
                            source=source,
                            sourceURL=overrides.get(key, {}).get('url', url), factKey=key)
            item = dict(question=question, examDifficulty=row['exam'],
                        verification=overrides.get(key, {'url': url, 'note': 'Reviewed chapter reference.'}))
            item['contentHash'] = fingerprint(item)
            result.append(item)
    assert len({r['question']['id'] for r in result}) == len(result)
    assert len({r['question']['factKey'] for r in result}) == len(result)
    return sorted(result, key=lambda r: (r['question']['libraryCategory'], r['question']['factKey']))


def approved():
    decisions = read('Reference/premium-editorial-review.json', {})
    result = []
    for item in candidates():
        review = decisions.get(item['question']['factKey'])
        if review is None:
            continue
        assert review['contentHash'] == item['contentHash'], 'Changed question needs fresh editorial review'
        assert review['decision'] in {'approved', 'rejected'} and review['reason']
        if review['decision'] == 'approved':
            result.append(item)
    return result


def tokens(question):
    value = question['text'] + ' ' + question['answers'][question['correctIndex']]
    return {t for t in re.findall(r'[a-z]+', value.casefold()) if len(t) > 2 and t not in EXCLUDED}


def audit():
    new = candidates()
    # Fixed source baseline, not the compiled library which will also contain additions.
    from build_library_bank import compile_bank
    baseline, _ = compile_bank(include_premium=False)
    assert len(baseline['questions']) == 1522
    old = baseline['questions']
    new_questions = [r['question'] for r in new]
    questions = old + new_questions
    sets = [tokens(q) for q in questions]
    frequency = collections.Counter(t for ts in sets for t in ts)
    weight = {t: math.log(1 + len(sets) / n) for t, n in frequency.items()}
    pairs = []
    for index, question in enumerate(new_questions, len(old)):
        ranked = []
        for other, comparison in enumerate(questions):
            if other == index:
                continue
            common, union = sets[index] & sets[other], sets[index] | sets[other]
            score = sum(weight[t] for t in common) / max(1, sum(weight[t] for t in union))
            same_answer = question['answers'][question['correctIndex']].casefold() == comparison['answers'][comparison['correctIndex']].casefold()
            ranked.append((score, same_answer, other))
        ranked.sort(reverse=True)
        selected = {other for _, _, other in ranked[:3]}
        selected.update(other for score, same, other in ranked if score >= .38 or (same and score >= .12))
        for score, same, other in ranked:
            if other in selected:
                comparison = questions[other]
                pairs.append(dict(factKey=question['factKey'], otherID=comparison['id'],
                                  otherFact=comparison.get('factKey'), similarity=round(score, 4),
                                  sameAnswer=same, prompt=question['text'], otherPrompt=comparison['text'],
                                  answer=question['answers'][question['correctIndex']],
                                  otherAnswer=comparison['answers'][comparison['correctIndex']]))
    return dict(baselineCount=len(old), candidateCount=len(new), pairs=pairs,
                note='Candidate queue for individual review; scores do not establish semantic uniqueness or factual accuracy.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--audit', action='store_true')
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    value = audit() if args.audit else candidates()
    if args.output:
        args.output.write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    else:
        print(json.dumps(value, ensure_ascii=False, indent=2))
