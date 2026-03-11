import google.generativeai as genai
import sys

keys = [
    "AIzaSyC6lNbvbceHbwW09ylv6DddslkgHY4RJoA",
    "AIzaSyC6INbvbceHbwW09ylv6DddslkgHY4RJoA",
    "AIzaSyC6lNbvbceHbwWO9ylv6DddslkgHY4RJoA",
    "AIzaSyC6INbvbceHbwWO9ylv6DddslkgHY4RJoA",
    "AIzaSyC6lN6vbceHbwW09ylv6DddslkgHY4RJoA",
    "AIzaSyC6IN6vbceHbwW09ylv6DddslkgHY4RJoA"
]

for k in keys:
    print(f"Testing {k}...")
    try:
        genai.configure(api_key=k)
        model = genai.GenerativeModel("gemini-2.0-flash")
        response = model.generate_content("Hi")
        print(f"SUCCESS: {k}")
        sys.exit(0)
    except Exception as e:
        print(f"FAILED: {e}")
