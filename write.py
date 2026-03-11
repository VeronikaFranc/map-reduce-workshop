import argparse
import random
import uuid

fruits = [
    "apple",
    "apple",
    "apple",
    "banana",
    "orange",
    "orange",
]

def write_entries(entries: int, outfile_path: str):
    with open(outfile_path, "w") as outfile:
        for _ in range(entries):
            outfile.write(f"{uuid.uuid4()},{random.choice(fruits)}\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--entries", "-e", type=int, required=True)
    parser.add_argument("--outfile", "-o", type=str, required=True)
    args = parser.parse_args()
    write_entries(args.entries, args.outfile)
