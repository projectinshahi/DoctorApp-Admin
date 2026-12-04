import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theam/theam_dart.dart';
import '../../models/course_get_model.dart';
import '../../provider/course_provider.dart';

/// Edits a course's title, status, access type and display order.
/// Opened from the course page's Settings tab (Content/course_settings_tab.dart).
/// Pops true when saved.
class EditCourseDialog extends StatefulWidget {
  final CourseListGetModel course;
  const EditCourseDialog({super.key, required this.course});

  @override
  State<EditCourseDialog> createState() => _EditCourseDialogState();
}

class _EditCourseDialogState extends State<EditCourseDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _displayOrderController;

  late String _status;
  late String _accessType;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.course.title);
    _displayOrderController = TextEditingController(
      text: widget.course.displayOrder.toString(),
    );
    _status = widget.course.status;
    _accessType = widget.course.accessType;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _displayOrderController.dispose();
    super.dispose();
  }

  Future<void> _handleSave(CourseProvider courseProvider) async {
    if (!_formKey.currentState!.validate()) return;

    final success = await courseProvider.updateCourse(
      courseId: widget.course.id,
      title: _titleController.text.trim(),
      status: _status,
      accessType: _accessType,
      displayOrder: int.tryParse(_displayOrderController.text.trim()),
    );

    if (!mounted) return;

    if (success) {
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            courseProvider.updateErrorMessage ?? 'Failed to update course',
          ),
          backgroundColor: LmsColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Consumer<CourseProvider>(
              builder: (context, courseProvider, child) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            "Edit course",
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: LmsColors.textDark,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: courseProvider.isUpdating
                              ? null
                              : () => Navigator.pop(context, false),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    if (courseProvider.updateErrorMessage != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: LmsColors.errorBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: LmsColors.errorBorder),
                        ),
                        child: Text(
                          courseProvider.updateErrorMessage!,
                          style: const TextStyle(
                            color: LmsColors.error,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    const Text(
                      "Title",
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: LmsColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _titleController,
                      enabled: !courseProvider.isUpdating,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: LmsColors.bg,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 14),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: LmsColors.border),
                        ),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? "Title is required"
                          : null,
                    ),

                    const SizedBox(height: 18),

                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Status",
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: LmsColors.textDark,
                                ),
                              ),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String>(
                                initialValue: _status,
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: LmsColors.bg,
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 14),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide:
                                    const BorderSide(color: LmsColors.border),
                                  ),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                      value: "draft", child: Text("Draft")),
                                  DropdownMenuItem(
                                      value: "published",
                                      child: Text("Published")),
                                  DropdownMenuItem(
                                      value: "archived",
                                      child: Text("Archived")),
                                ],
                                onChanged: courseProvider.isUpdating
                                    ? null
                                    : (v) => setState(
                                        () => _status = v ?? _status),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Access type",
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: LmsColors.textDark,
                                ),
                              ),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String>(
                                initialValue: _accessType,
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: LmsColors.bg,
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 14),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide:
                                    const BorderSide(color: LmsColors.border),
                                  ),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                      value: "free", child: Text("Free")),
                                  DropdownMenuItem(
                                      value: "premium",
                                      child: Text("Premium")),
                                ],
                                onChanged: courseProvider.isUpdating
                                    ? null
                                    : (v) => setState(
                                        () => _accessType = v ?? _accessType),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    const Text(
                      "Display order",
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: LmsColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _displayOrderController,
                      enabled: !courseProvider.isUpdating,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: LmsColors.bg,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 14),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: LmsColors.border),
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return "Required";
                        if (int.tryParse(v.trim()) == null) {
                          return "Must be a number";
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 26),

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: courseProvider.isUpdating
                                ? null
                                : () => Navigator.pop(context, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: LmsColors.textDark,
                              side: const BorderSide(color: LmsColors.border),
                              padding:
                              const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text("Cancel"),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: courseProvider.isUpdating
                                ? null
                                : () => _handleSave(courseProvider),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: LmsColors.primary,
                              foregroundColor: Colors.white,
                              padding:
                              const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: courseProvider.isUpdating
                                ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                                : const Text("Save changes"),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}