"""Read Galleonaire's public release status without logging contacts or signed URLs."""
import base64
import json
import os
from apple_accounts import Apple
from beta_metadata import resolve_app
from beta_release import query


def inspect(apple, number):
    app = resolve_app(apple)
    if app != '6811170867':
        raise ValueError("Unexpected app")

    def get(path):
        return apple.request('GET', path)['data']

    result = {'app': app, 'versions': [], 'candidate': [], 'reviews': []}
    for version in get('apps/' + app + '/appStoreVersions?limit=50'):
        attrs = version['attributes']
        if attrs['platform'] != 'IOS':
            continue
        entry = {k: attrs.get(k) for k in ('versionString', 'appStoreState', 'appVersionState', 'releaseType')}
        base = 'appStoreVersions/' + version['id']
        build = get(base + '/build')
        entry['build'] = build['attributes']['version'] if build else None
        if attrs['appStoreState'] not in ('REPLACED_WITH_NEW_VERSION', 'REMOVED_FROM_SALE'):
            entry['locales'] = [loc['attributes']['locale'] for loc in get(base + '/appStoreVersionLocalizations')]
        result['versions'].append(entry)
    for b in get(query('builds', app=app, version=number)):
        release = get('builds/' + b['id'] + '/preReleaseVersion')
        fields = ('version', 'processingState', 'expired', 'usesNonExemptEncryption', 'buildAudienceType')
        result['candidate'].append(dict({k: b['attributes'].get(k) for k in fields},
                                        marketingVersion=release['attributes']['version'],
                                        platform=release['attributes']['platform']))
    for r in get('apps/' + app + '/reviewSubmissions?limit=100'):
        result['reviews'].append(r['attributes']['state'])
    return result


if __name__ == '__main__':
    apple = Apple(base64.b64decode(os.environ['APP_STORE_CONNECT_KEY_BASE64']),
                  os.environ['APP_STORE_CONNECT_KEY_ID'], os.environ['APP_STORE_CONNECT_ISSUER_ID'])
    print(json.dumps(inspect(apple, '92')), flush=True)
