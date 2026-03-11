import requests
from bs4 import BeautifulSoup

url = "https://halkaarz.net/luxera-gayrimenkul-yatirim-ortakligi-a-s"
r = requests.get(url, headers={'User-Agent': 'Mozilla/5.0'})
soup = BeautifulSoup(r.text, 'html.parser')

tables = soup.find_all('table')
print(f"Found {len(tables)} tables")
for i, t in enumerate(tables):
    print(f"--- Table {i} ---")
    headers = [th.text.strip() for th in t.find_all('th')]
    print(f"Headers: {headers}")
    first_row = [td.text.strip() for td in t.find_all('td')][:4]
    print(f"First row sample: {first_row}")
