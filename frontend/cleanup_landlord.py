
import os

filename = 'c:\\Users\\USER\\celebrity_housing\\frontend\\lib\\landlord_profile_page.dart'
with open(filename, 'r', encoding='utf-8') as f:
    lines = f.readlines()

# Find the start of the junk
# It's after the first } that is at the end of _buildPropertyCardItem
# Wait, let's find the sequence of junk lines.
start_junk = -1
for i in range(len(lines)):
    if '                            ]' in lines[i] and '                          );' in lines[i+1]:
        start_junk = i
        break

if start_junk != -1:
    # Remove from start_junk up to the next method start
    end_junk = start_junk
    while end_junk < len(lines) and 'Widget' not in lines[end_junk]:
        end_junk += 1
    
    del lines[start_junk:end_junk]
    with open(filename, 'w', encoding='utf-8') as f:
        f.writelines(lines)
    print(f"Removed junk starting at line {start_junk+1}")
else:
    print("Junk not found.")
