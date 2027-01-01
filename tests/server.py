"""Serve a folder on a free port, written to the file argv[2]. The first folder of the path picks a fault for the rest."""
import collections
import http.server
import os
import sys
import time

first = {}
last = {}
count = collections.Counter()


class Handler(http.server.SimpleHTTPRequestHandler):
    def send_head(self):
        _, fault, name = self.path.split('?')[0].split('/', 2)
        now = time.monotonic()
        first.setdefault(self.path, now)
        count[self.path] += 1
        status = {'ok': 0, 'denied': 403, 'once': 403 * (count[self.path] == 1),
                  'outage': 429 * (name == 'part1.ts' and now - first[self.path] < 2),
                  'gone': 404 * (name == 'part1.ts'), 'most': 404 * (name[:4] == 'part' and name != 'part0.ts'),
                  'late': 404 * (name == 'part1.ts' and (count[self.path] <= 12 or now - last[self.path] < 0.5))}[fault]
        last[self.path] = now
        if status:
            return self.send_error(status)
        self.path = '/' + name
        return super().send_head()

    def log_message(self, *args):
        print(self.path, file=sys.stderr, flush=True)


os.chdir(sys.argv[1])
server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
with open(sys.argv[2] + '.new', 'w') as out:
    out.write(str(server.server_port))
os.rename(sys.argv[2] + '.new', sys.argv[2])
server.serve_forever()
