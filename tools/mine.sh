#!/usr/bin/env bash
# Commit only YOUR lines from the shared checkout, while other sessions keep uncommitted edits in the same files.
#
#   tools/mine.sh snap TAG FILE...           before your FIRST edit of each file: claims it for TAG and keeps a copy
#                                            of it as it stands (other sessions' uncommitted lines included)
#   tools/mine.sh commit TAG -m MSG FILE...  commits HEAD + (your file now - that copy) for each FILE; new files whole;
#                                            then frees the claims (snap again before editing them further)
#   tools/mine.sh who [FILE...]              who holds which claim
#   tools/mine.sh drop TAG [FILE...]         frees TAG's claims without committing (all of TAG's when no FILE)
#
# A claim stops two helpers editing one file at once: snap fails if another TAG holds it (wait, or tell the lead).
# Your lines and theirs must not overlap (git merge-file); if they do, nothing is committed and it says so.
# The commit is made on a temporary index against HEAD's tree, master moves only if HEAD is still that parent
# (else it retries on the new HEAD), and the shared index is then set to the new HEAD for those paths, so nobody's
# next commit undoes yours (memory: shared-index-commits). Files: .git/mine/.
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1
ROOT=$(pwd)
GD=$(git rev-parse --git-dir)
MINE="$GD/mine"
mkdir -p "$MINE/claims" "$MINE/snaps"
key() { printf '%s' "$1" | sed 's#[/\\]#__#g'; }
die() { echo "mine.sh: $*" >&2; exit 1; }

cmd="${1:-}"; shift || true
case "$cmd" in
snap)
	tag="${1:?TAG}"; shift
	[ $# -gt 0 ] || die "snap: no files"
	for f in "$@"; do
		f="${f#./}"; k=$(key "$f")
		if [ -f "$MINE/claims/$k" ]; then
			holder=$(cat "$MINE/claims/$k")
			[ "$holder" = "$tag" ] && { echo "SNAP $f (already yours)"; continue; }
			die "$f is claimed by '$holder'; wait for it or tell the lead"
		fi
		( set -o noclobber; echo "$tag" > "$MINE/claims/$k" ) 2>/dev/null || die "$f was just claimed by $(cat "$MINE/claims/$k")"
		if [ -f "$f" ]; then
			git hash-object -w --path="$f" -- "$f" > "$MINE/snaps/$k"   # (normalised: LF, as git stores it)
		else
			echo "NEW" > "$MINE/snaps/$k"
		fi
		echo "SNAP $f -> $tag"
	done
	;;
commit)
	tag="${1:?TAG}"; shift
	[ "${1:-}" = "-m" ] || die "commit: TAG -m MSG FILE..."
	msg="$2"; shift 2
	[ $# -gt 0 ] || die "commit: no files"
	files=()
	for f in "$@"; do
		f="${f#./}"; k=$(key "$f")
		[ -f "$MINE/claims/$k" ] && [ "$(cat "$MINE/claims/$k")" = "$tag" ] || die "$f is not claimed by $tag (snap it before editing)"
		files+=("$f")
	done
	tmpd=$(mktemp -d)
	trap 'rm -rf "$tmpd"' EXIT
	for attempt in 1 2 3 4 5 6 7 8; do
		P=$(git rev-parse HEAD)
		export GIT_INDEX_FILE="$tmpd/index"
		git read-tree "$P"
		for f in "${files[@]}"; do
			k=$(key "$f"); snap=$(cat "$MINE/snaps/$k")
			if [ ! -f "$f" ]; then
				git rm -q --cached --ignore-unmatch -- "$f"; continue
			fi
			mode=100644; [ -x "$f" ] && mode=100755
			if [ "$snap" = "NEW" ] || ! git cat-file -e "$P:$f" 2>/dev/null; then
				blob=$(git hash-object -w --path="$f" -- "$f")
			else
				git cat-file blob "$P:$f" > "$tmpd/head"
				git cat-file blob "$snap" > "$tmpd/base"
				git cat-file blob "$(git hash-object -w --path="$f" -- "$f")" > "$tmpd/now"
				if cmp -s "$tmpd/head" "$tmpd/base"; then
					cp "$tmpd/now" "$tmpd/out"  # (nobody else changed it since the snap: take it whole; binary files cannot merge)
				elif ! git merge-file -p "$tmpd/head" "$tmpd/base" "$tmpd/now" > "$tmpd/out"; then
					unset GIT_INDEX_FILE
					die "$f: your lines overlap lines that differ from HEAD (another session's, or a commit since your snap); nothing committed"
				fi
				blob=$(git hash-object -w --no-filters "$tmpd/out")
				mode=$(git ls-tree "$P" -- "$f" | awk '{print $1}')
			fi
			git update-index --add --cacheinfo "$mode,$blob,$f"
		done
		tree=$(git write-tree)
		unset GIT_INDEX_FILE
		[ "$tree" != "$(git rev-parse "$P^{tree}")" ] || die "nothing to commit: your copies match HEAD"
		new=$(printf '%s\n' "$msg" | git commit-tree "$tree" -p "$P")
		if git update-ref refs/heads/master "$new" "$P" 2>/dev/null; then
			for i in 1 2 3 4 5 6 7 8 9 10; do
				git reset -q "$new" -- "${files[@]}" 2>/dev/null && break
				sleep 1
			done
			for f in "${files[@]}"; do k=$(key "$f"); rm -f "$MINE/claims/$k" "$MINE/snaps/$k"; done
			echo "COMMITTED $(git rev-parse --short "$new") ($tag): $(git show --format= --name-only "$new" | tr '\n' ' ')"
			exit 0
		fi
		sleep $((attempt))
	done
	die "master kept moving; try again"
	;;
who)
	if [ $# -eq 0 ]; then
		for c in "$MINE"/claims/*; do [ -f "$c" ] && echo "$(basename "$c" | sed 's#__#/#g')  $(cat "$c")"; done; true
	else
		for f in "$@"; do k=$(key "${f#./}"); [ -f "$MINE/claims/$k" ] && echo "$f  $(cat "$MINE/claims/$k")" || echo "$f  free"; done
	fi
	;;
drop)
	tag="${1:?TAG}"; shift
	for c in "$MINE"/claims/*; do
		[ -f "$c" ] || continue
		[ "$(cat "$c")" = "$tag" ] || continue
		f=$(basename "$c" | sed 's#__#/#g')
		if [ $# -gt 0 ]; then printf '%s\n' "$@" | sed 's#^\./##' | grep -qxF "$f" || continue; fi
		rm -f "$c" "$MINE/snaps/$(basename "$c")"; echo "DROP $f"
	done
	;;
*) sed -n '2,16p' "$0"; exit 1 ;;
esac
