
filename = 'c:\\Users\\USER\\celebrity_housing\\frontend\\lib\\landlord_profile_page.dart'
with open(filename, 'r', encoding='utf-8') as f:
    content = f.read()

stack = []
for i, char in enumerate(content):
    if char == '{':
        stack.append(i)
    elif char == '}':
        if not stack:
            print(f"Extra closing brace at index {i}")
        else:
            stack.pop()

if stack:
    print(f"Unclosed braces at indices: {stack}")
else:
    print("Braces are balanced.")
