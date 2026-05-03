
import os

filename = 'c:\\Users\\USER\\celebrity_housing\\frontend\\lib\\landlord_profile_page.dart'
with open(filename, 'r', encoding='utf-8') as f:
    lines = f.readlines()

# Find the junk: ] followed by ); followed by },
# Actually, looking at the view_file:
# 988:   }
# 989:                             ]
# 990:                           );
# 991:                          },
# 992:                        ),

new_lines = []
skip = False
for i in range(len(lines)):
    if '                            ]' in lines[i] and i+1 < len(lines) and '                          );' in lines[i+1]:
        skip = True
        # Find the next Widget definition to stop skipping
        # Or just skip a fixed number of lines if it's always the same
        continue
    
    if skip:
        if 'Widget' in lines[i]:
            skip = False
            new_lines.append(lines[i])
        continue
    
    new_lines.append(lines[i])

with open(filename, 'w', encoding='utf-8') as f:
    f.writelines(new_lines)
print("Second cleanup done.")
