"""Display full question content in numbered batches for individual editorial review."""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('start', type=int)
    parser.add_argument('end', type=int)
    args = parser.parse_args()
    bank = json.loads((ROOT / 'Reference/library-original-1500.json').read_text(encoding='utf-8'))
    for index, question in enumerate(bank['questions'], 1):
        if args.start <= index <= args.end:
            q = question
            print(json.dumps([index, q['id'], q['level'], q['text'], q['answers'], q['correctIndex'], q['explanation'], q['source'], q.get('sourceURL')], ensure_ascii=False))
