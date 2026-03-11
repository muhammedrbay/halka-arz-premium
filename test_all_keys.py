import google.generativeai as genai
import sys
import itertools

# Base string with placeholders
base_parts = [
    "AIzaSyC6", 
    ["l", "I", "1"], # pos 8
    "NbvbceHbwW", 
    ["0", "O", "o"], # pos 19
    "9y",
    ["l", "I", "1"], # pos 22
    "v6Ddds",
    ["l", "I", "1"], # pos 29
    "kgHY4RJoA"
]

combos = list(itertools.product(base_parts[1], base_parts[3], base_parts[5], base_parts[7]))
keys = []
for c in combos:
    key = base_parts[0] + c[0] + base_parts[2] + c[1] + base_parts[4] + c[2] + base_parts[6] + c[3] + base_parts[8]
    keys.append(key)

print(f"Testing {len(keys)} keys...")

for k in keys:
    try:
        genai.configure(api_key=k)
        model = genai.GenerativeModel("gemini-2.0-flash")
        model.generate_content("Hi")
        print(f"\nSUCCESS: {k}")
        with open("/Users/muhammed/Desktop/halka_arz/valid_key.txt", "w") as f:
            f.write(k)
        sys.exit(0)
    except Exception as e:
        # print(".", end="", flush=True)
        pass

print("\nFAILED ALL")
