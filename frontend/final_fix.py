
import os

filename = 'c:\\Users\\USER\\celebrity_housing\\frontend\\lib\\landlord_profile_page.dart'
with open(filename, 'r', encoding='utf-8') as f:
    lines = f.readlines()

# Fix 1: Restore _buildStatCard
for i in range(len(lines)):
    if 'Widget _buildPropertyCardItem(String label, String value, String subtitle) {' in lines[i]:
        lines[i] = lines[i].replace('_buildPropertyCardItem', '_buildStatCard')
        break

# Fix 2: Close the build method correctly
# Find the spot where build method should end
for i in range(len(lines)):
    if 'itemBuilder: (context, index) => _buildPropertyCardItem(properties[index]),' in lines[i]:
        if i + 1 < len(lines) and '                                 ),' in lines[i+1]:
            # Insert the closing sequence
            closing_code = [
                '                             ],\n',
                '                           );\n',
                '                         },\n',
                '                       ),\n',
                '                    ],\n',
                '                  ),\n',
                '                ),\n',
                '              ),\n',
                '            ],\n',
                '          );\n',
                '        },\n',
                '      ),\n',
                '    );\n',
                '  }\n',
                '\n'
            ]
            # Check if it's already there (to avoid duplicates)
            if '                             ],' not in lines[i+2]:
                lines[i+2:i+2] = closing_code
            break

# Fix 3: Ensure the class is closed at the very end
if lines[-1].strip() != '}':
    lines.append('\n}\n')
elif lines[-2].strip() == '}':
    # Check if we have enough closing braces
    # Actually, the brace checker said depth 4.
    # So we need to add 3 more } at the very end if we didn't add them at Fix 2.
    # Wait, Fix 2 adds the closing braces for build method.
    pass

with open(filename, 'w', encoding='utf-8') as f:
    f.writelines(lines)
print("Structural fixes applied.")
