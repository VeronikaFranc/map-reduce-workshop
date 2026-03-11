import sys


def read_entries(stream):
    counts = {}
    for line in stream:
        _, fruit = line.strip().split(",")
        counts[fruit] = counts.get(fruit, 0) + 1
    for fruit, count in sorted(counts.items()):
        print(f"{fruit}: {count}")


if __name__ == "__main__":
    read_entries(sys.stdin)
