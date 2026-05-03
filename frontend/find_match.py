
filename = 'c:\\Users\\USER\\celebrity_housing\\frontend\\lib\\landlord_profile_page.dart'
with open(filename, 'r', encoding='utf-8') as f:
    content = f.read()

# Start of class at index 632
start_idx = 632
depth = 1
for i in range(start_idx + 1, len(content)):
    if content[i] == '{':
        depth += 1
    elif content[i] == '}':
        depth -= 1
        if depth == 0:
            print(f"Class starting at 632 closes at index {i}")
            # Find line number
            curr_idx = 0
            with open(filename, 'r', encoding='utf-8') as f2:
                for line_num, line in enumerate(f2, 1):
                    if curr_idx <= i < curr_idx + len(line):
                        print(f"Which is on line {line_num}: {line.strip()}")
                        break
                    curr_idx += len(line)
            break
if depth > 0:
    print(f"Class starting at 632 never closes (depth={depth})")
