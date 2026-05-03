
import os

filename = 'c:\\Users\\USER\\celebrity_housing\\frontend\\lib\\landlord_profile_page.dart'
with open(filename, 'r', encoding='utf-8') as f:
    lines = f.readlines()

# Find the spot after itemBuilder
for i in range(len(lines)):
    if 'itemBuilder: (context, index) => _buildPropertyCardItem(properties[index]),' in lines[i]:
        # The next line should be ),
        if i + 1 < len(lines) and '                                 ),' in lines[i+1]:
            # Insert the closing code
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
            lines[i+2:i+2] = closing_code
            break

with open(filename, 'w', encoding='utf-8') as f:
    f.writelines(lines)
print("Restored closing code.")
