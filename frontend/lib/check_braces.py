content = open('chat_page.dart').read()
stack = []
for i,ch in enumerate(content):
    if ch=='{': stack.append(i)
    elif ch=='}':
        if not stack: print(f'Unmatched closing brace at {i}')
        else: stack.pop()
if stack: print(f'Unclosed openings at {stack}')
else: print('All balanced')
