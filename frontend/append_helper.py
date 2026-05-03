
import os

filename = 'c:\\Users\\USER\\celebrity_housing\\frontend\\lib\\landlord_profile_page.dart'
with open(filename, 'r', encoding='utf-8') as f:
    lines = f.readlines()

# Find the last closing brace
last_brace_index = -1
for i in range(len(lines) - 1, -1, -1):
    if '}' in lines[i]:
        last_brace_index = i
        break

if last_brace_index != -1:
    helper_method = """
  Widget _buildPropertyItem(QueryDocumentSnapshot<Map<String, dynamic>> propDoc) {
    final data = propDoc.data();
    final name = data['name'] as String? ?? 'Untitled Property';
    final location = data['location'] as String? ?? 'Unknown';
    final price = data['price'] as String? ?? '0';
    final mediaUrls = (data['mediaUrls'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
    final isRented = (data['status'] as String?) == 'rented' || (data['available'] as bool?) == false;
    final imageUrl = mediaUrls.isNotEmpty ? mediaUrls.first.toString() : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isRented ? Colors.grey[300]! : const Color(0xFF0052CC).withAlpha(40),
          width: isRented ? 1 : 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(6),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => PropertyDetailsPage(propertyId: propDoc.id),
              ),
            );
          },
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: imageUrl.isNotEmpty
                      ? Image.network(
                          imageUrl,
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => Container(
                            width: 60,
                            height: 60,
                            color: Colors.grey[200],
                            child: const Icon(Icons.home, size: 24, color: Colors.grey),
                          ),
                        )
                      : Container(
                          width: 60,
                          height: 60,
                          color: Colors.grey[200],
                          child: const Icon(Icons.home, size: 24, color: Colors.grey),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        name,
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: isRented ? Colors.grey[600] : Colors.black,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.location_on_outlined, size: 12, color: Colors.grey[500]),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              location,
                              style: GoogleFonts.inter(fontSize: 12, color: Colors.grey[500]),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            '\\u20A6${NumberFormat("#,###").format(int.tryParse(price.replace(RegExp(r"[^0-9]"), "")) ?? 0)}/yr',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: const Color(0xFF0052CC),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: isRented ? Colors.grey[200] : Colors.green[50],
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isRented ? Colors.grey[400]! : Colors.green[200]!,
                                width: 1,
                              ),
                            ),
                            child: Text(
                              isRented ? 'Rented' : 'Active',
                              style: GoogleFonts.inter(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: isRented ? Colors.grey[600] : Colors.green[700],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
"""
    # Wait, I need to fix the Python script to not use NumberFormat which is not in Python
    # Actually, I'll just put the text as a string.
    
    lines[last_brace_index] = lines[last_brace_index].replace('}', helper_method)
    
    with open(filename, 'w', encoding='utf-8') as f:
        f.writelines(lines)
    print("Successfully appended helper method.")
