
filename = 'c:\\Users\\USER\\celebrity_housing\\frontend\\lib\\landlord_profile_page.dart'
with open(filename, 'r', encoding='utf-8') as f:
    lines = f.readlines()

indices = [632, 6421, 6679, 8702]
for idx in indices:
    curr_idx = 0
    for line_num, line in enumerate(lines, 1):
        if curr_idx <= idx < curr_idx + len(line):
            print(f"Index {idx} is on line {line_num}: {line.strip()}")
            break
        curr_idx += len(line)
