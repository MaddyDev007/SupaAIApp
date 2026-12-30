// import 'dart:convert';
// import 'dart:io';
// import 'package:file_selector/file_selector.dart';
// import 'package:flutter/material.dart';
// import 'package:flutter/services.dart';
// import 'package:http/http.dart' as http;
// import 'package:smartclass/secrets.dart';
// import 'package:smartclass/widgets/value_listenable_builder2.dart';
// import 'package:supabase_flutter/supabase_flutter.dart';
// import 'package:smartclass/services/supabase_upload_service.dart';

// class UploadMaterialPage extends StatefulWidget {
//   final String classId; // ✅ NEW: class-based

//   const UploadMaterialPage({super.key, required this.classId});

//   @override
//   State<UploadMaterialPage> createState() => _UploadMaterialPageState();
// }

// class _UploadMaterialPageState extends State<UploadMaterialPage> {
//   final supabase = Supabase.instance.client;

//   XFile? selectedFile;

//   bool uploading = false;
//   bool generatingQuiz = false;
//   bool generatingExam = false;
//   bool uploaded = false;
//   bool examGenerated = false;
//   bool quizGenerated = false;

//   final TextEditingController subjectCtrl = TextEditingController();

//   String? uploadedMaterialId;
//   String? uploadedFileUrl;

//   final ValueNotifier<double> _uploadProgress = ValueNotifier(0);

//   final ValueNotifier<int> _uploadedBytes = ValueNotifier(0);
//   final ValueNotifier<int> _totalBytes = ValueNotifier(0);
//   SupabaseDioUploadService? _uploadService;
//   bool _uploadDialogOpen = false;

//   @override
//   void initState() {
//     super.initState();
//     SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
//   }

//   @override
//   void dispose() {
//     _uploadService?.cancelUpload();
//     subjectCtrl.dispose();
//     SystemChrome.setPreferredOrientations(DeviceOrientation.values);
//     super.dispose();
//   }
  
import 'dart:convert';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:smartclass/secrets.dart';
import 'package:smartclass/widgets/value_listenable_builder2.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:smartclass/services/supabase_upload_service.dart';
import 'package:smartclass/screens/theme/theme_service.dart';
import 'package:smartclass/widgets/liquid_glass.dart';
import 'package:smartclass/widgets/liquid_glass_field.dart';

class UploadMaterialPage extends StatefulWidget {
  final String classId;

  const UploadMaterialPage({super.key, required this.classId});

  @override
  State<UploadMaterialPage> createState() => _UploadMaterialPageState();
}

class _UploadMaterialPageState extends State<UploadMaterialPage> {
  final supabase = Supabase.instance.client;

  XFile? selectedFile;

  bool uploading = false;
  bool generatingQuiz = false;
  bool generatingExam = false;
  bool uploaded = false;
  bool examGenerated = false;
  bool quizGenerated = false;

  final TextEditingController subjectCtrl = TextEditingController();

  String? uploadedMaterialId;
  String? uploadedFileUrl;

  final ValueNotifier<double> _uploadProgress = ValueNotifier(0);
  final ValueNotifier<int> _uploadedBytes = ValueNotifier(0);
  final ValueNotifier<int> _totalBytes = ValueNotifier(0);

  SupabaseDioUploadService? _uploadService;
  bool _uploadDialogOpen = false;

  // ✅ NEW
  String? className;
  bool loadingClass = true;

  Widget _styleActionButton({
    required IconData icon,
    required Widget label,
    required VoidCallback? onPressed,
    required Color color,
  }) {
    final liquid = ThemeService.appStyleNotifier.value == AppStyle.liquidGlass;
    final content = SizedBox(
      width: double.infinity,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: liquid ? Theme.of(context).primaryColor : Colors.white),
          const SizedBox(width: 8),
          DefaultTextStyle.merge(
            style: TextStyle(
              color: liquid ? Theme.of(context).primaryColor : Colors.white,
            ),
            child: label,
          ),
        ],
      ),
    );

    if (liquid) {
      return LiquidGlass(
        radius: 16,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
        onTap: onPressed,
        
        child: content,
      );
    }

    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: content,
    );
  }

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    fetchClassName();
  }

  @override
  void dispose() {
    _uploadService?.cancelUpload();
    subjectCtrl.dispose();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  // Display field-level API validation errors returned by the backend.
  String _apiErrorMessage(http.Response response) {
    final fallback = 'Request failed (${response.statusCode}).';

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final rawMessage = decoded['message'] ?? decoded['detail'];
        final message = rawMessage is String && rawMessage.trim().isNotEmpty
            ? rawMessage.trim()
            : fallback;

        final rawDetails = decoded['details'];
        if (rawDetails is List) {
          final lines = rawDetails.whereType<Map>().map((item) {
            final field = item['field']?.toString() ?? '';
            final detail = item['message']?.toString() ?? '';
            if (field.isEmpty) return detail;
            return '$field: $detail';
          }).where((line) => line.isNotEmpty).toList();

          if (lines.isNotEmpty) {
            return '$message\n${lines.join("\n")}';
          }
        }

        if (rawMessage is String && rawMessage.trim().isNotEmpty) {
          return rawMessage.trim();
        }
      }
    } catch (_) {
      // Fall back to the raw response when the server did not return JSON.
    }

    return response.body.trim().isNotEmpty
        ? response.body.trim()
        : fallback;
  }

  // ✅ FETCH CLASS NAME
  Future<void> fetchClassName() async {
    try {
      final res = await supabase
          .from('classes')
          .select('name')
          .eq('id', widget.classId)
          .single();

      setState(() {
        className = res['name'];
        loadingClass = false;
        subjectCtrl.text = className!;
      });
    } catch (e) {
      setState(() => loadingClass = false);
    }
  }


  // ---------------- PICK PDF ----------------
  Future<void> pickPDF() async {
    final typeGroup = XTypeGroup(label: 'pdf', extensions: ['pdf']);
    final XFile? file = await openFile(acceptedTypeGroups: [typeGroup]);

    if (file != null) {
      setState(() => selectedFile = file);
    }
  }

  // ---------------- UPLOAD PROGRESS DIALOG ----------------
  Widget _uploadProgressBar(double progress, bool liquidGlass) {
    if (!liquidGlass) {
      return LinearProgressIndicator(
        color: Theme.of(context).primaryColor,
        value: progress == 0 ? null : progress,
      );
    }

    return LiquidGlass(
      radius: 20,
      padding: EdgeInsets.zero,
      refract: false,
      interactive: false,
      child: SizedBox(
        height: 12,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(100),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // ColoredBox(
              //   color: Theme.of(context).primaryColor.withValues(alpha: 0.42),
                
              // ),
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: progress.clamp(0.0, 1.0),
                child: ColoredBox(color: Theme.of(context).primaryColor),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showUploadingDialog() async {
    _uploadDialogOpen = true;

    await showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: ThemeService.appStyleNotifier.value == AppStyle.liquidGlass
          ? Colors.black.withValues(alpha: 0.32)
          : null,
      builder: (dialogContext) => ValueListenableBuilder<AppStyle>(
        valueListenable: ThemeService.appStyleNotifier,
        builder: (context, style, _) {
          final liquidGlass = style == AppStyle.liquidGlass;
          final content = SizedBox(
            width: 320,
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Uploading material...',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 20),
                  ValueListenableBuilder<double>(
                    valueListenable: _uploadProgress,
                    builder: (context, p, _) {
                      final v = (p.clamp(0, 100)) / 100;
                      return Column(
                        children: [
                          _uploadProgressBar(v, liquidGlass),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${p.toStringAsFixed(0)}%'),
                              ValueListenableBuilder2<int, int>(
                                first: _uploadedBytes,
                                second: _totalBytes,
                                builder: (_, sent, total, __) {
                                  final sentMB = sent / (1024 * 1024);
                                  final totalMB = total / (1024 * 1024);
                                  return Text(
                                    total > 0
                                        ? '${sentMB.toStringAsFixed(2)} MB / ${totalMB.toStringAsFixed(2)} MB'
                                        : 'Preparing upload...',
                                    style: const TextStyle(fontSize: 13),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  liquidGlass
                      ? LiquidGlass(
                        refract: false,
                          radius: 16,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          onTap: () {
                            _uploadService?.cancelUpload();
                            if (_uploadDialogOpen) {
                              Navigator.of(dialogContext, rootNavigator: true).pop();
                              _uploadDialogOpen = false;
                            }
                          },
                          child: const SizedBox(
                            width: double.infinity,
                            child: Text(
                              'Cancel',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.red),
                            ),
                          ),
                        )
                      : ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () {
                            _uploadService?.cancelUpload();
                            if (_uploadDialogOpen) {
                              Navigator.of(dialogContext, rootNavigator: true).pop();
                              _uploadDialogOpen = false;
                            }
                          },
                          child: const Text('Cancel'),
                        ),
                ],
              ),
            ),
          );

          return AppStyleDialog(
            builder: (context, _) => WillPopScope(
              onWillPop: () async => false,
              child: Dialog(
                backgroundColor: liquidGlass
                    ? Colors.transparent
                    : Theme.of(context).cardColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                child: liquidGlass
                    ? LiquidGlass(
                        radius: 20,
                        padding: EdgeInsets.zero,
                         tint: Theme.of(context).cardColor.withValues(alpha: 1),
                        refract: false,
                        interactive: false,
                        child: content,
                      )
                    : content,
              ),
            ),
          );
        },
      ),
    );
  }

  // ---------------- UPLOAD MATERIAL (CLASS-BASED) ----------------
  Future<void> uploadMaterialOnly() async {
    if (selectedFile == null || subjectCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).cardColor,
          content: Text(
            '⚠️ Fill Title and pick a PDF',
            style: TextStyle(color: Theme.of(context).dividerColor),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
      return;
    }

    setState(() {
      uploading = true;
      uploaded = false;
    });

    _uploadProgress.value = 0;
    _uploadedBytes.value = 0;
    _totalBytes.value = 0;

    _uploadService = SupabaseDioUploadService(
      supabase,
      'lessons',
      rootPath: 'materials/${widget.classId}/${supabase.auth.currentUser!.id}',
    );

    _showUploadingDialog();

    try {
      /* final uploadService = SupabaseUploadService(
        supabase,
        'lessons',
        rootPath: 'materials/${widget.classId}', // ✅ class-based folder
      ); */
      final file = File(selectedFile!.path);

      final publicUrl = await _uploadService!.uploadFile(
        file,
        onUploadProgress: (p) => _uploadProgress.value = p,
        onBytesProgress: (sent, total) {
          _uploadedBytes.value = sent;
          _totalBytes.value = total;
        },
      );

      final res = await supabase
          .from('materials')
          .insert({
            'title': selectedFile!.name.replaceAll('.pdf', ''),
            'file_url': publicUrl,
            'subject': subjectCtrl.text.trim(),
            'class_id': widget.classId, // ✅ NEW
            'uploaded_by': supabase.auth.currentUser!.id,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select('id')
          .single();

      if (!mounted) return;
      uploadedMaterialId = res['id'];
      uploadedFileUrl = publicUrl;

      setState(() {
        uploaded = true;
        uploading = false;
      });
      _uploadProgress.value = 100;

      if (Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).cardColor,
          content: Text(
            '✅ Material uploaded successfully',
            style: TextStyle(color: Theme.of(context).dividerColor),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    } on UploadCancelledException {
      setState(() => uploading = false);

      if (_uploadDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        _uploadDialogOpen = false;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(
        backgroundColor: Theme.of(context).cardColor,
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
        content: Text('❌ Upload cancelled',style: TextStyle(color: Theme.of(context).dividerColor))));
    } catch (e) {
      if (!mounted) return;
      setState(() => uploading = false);
      if (Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).cardColor,
          content: Text(
            '❌ Upload Error: $e',
            style: TextStyle(color: Theme.of(context).dividerColor),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  // ---------------- GENERATE QUIZ ----------------
  Future<void> generateQuiz() async {
    if (uploadedMaterialId == null || uploadedFileUrl == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).cardColor,
          content: Text(
            '⚠️ Upload material first',
            style: TextStyle(color: Theme.of(context).dividerColor),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
      return;
    }

    setState(() {
      generatingQuiz = true;
      quizGenerated = false;
    });

    try {
      final user = supabase.auth.currentUser;
      if (user == null) {
        throw Exception("User not authenticated");
      }

      // ---------------- PAYLOAD FOR /upload ----------------
      final uploadPayload = {
        'pdf_url': uploadedFileUrl,
        'metadata': {
          'material_id': uploadedMaterialId,
          'class_id': widget.classId, // ✅ IMPORTANT
          'subject': subjectCtrl.text.trim(),
          'teacher_id': user.id,
        },
      };

      final uploadRes = await http.post(
        Uri.parse('${AppSecrets.backendURL}/upload/'),
        headers: {'Content-Type': 'application/json',
            'Authorization': 'Bearer ${supabase.auth.currentSession!.accessToken}'},
        body: jsonEncode(uploadPayload),
      );

      if (uploadRes.statusCode != 200) {
        throw Exception(_apiErrorMessage(uploadRes));
      }

      final uploadBody = jsonDecode(uploadRes.body) as Map<String, dynamic>;
      final questions = uploadBody['questions'];
      final textPreview = uploadBody['text_preview'];

      // ---------------- PAYLOAD FOR /quiz/store ----------------
      final storePayload = {
        'material_id': uploadedMaterialId,
        'class_id': widget.classId, // ✅ IMPORTANT
        'teacher_id': user.id,
        'subject': subjectCtrl.text.trim(),
        'questions': questions,
        'pdf_url': uploadedFileUrl,
        'text_preview': textPreview,
      };

      final storeRes = await http.post(
        // Uri.parse("http://10.0.2.2:8000/quiz/store"),
        Uri.parse('${AppSecrets.backendURL}/quiz/store'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${supabase.auth.currentSession!.accessToken}',
        },
        body: jsonEncode(storePayload),
      );

      if (storeRes.statusCode != 200) {
        throw Exception(_apiErrorMessage(storeRes));
      }

      if (!mounted) return;
      setState(() {
        generatingQuiz = false;
        quizGenerated = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).cardColor,
          content: Text(
            '✅ Quiz generated successfully',
            style: TextStyle(color: Theme.of(context).dividerColor),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        generatingQuiz = false;
        quizGenerated = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).cardColor,
          content: Text(
            '❌ Quiz Generation Error: $e',
            style: TextStyle(color: Theme.of(context).dividerColor),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  // ---------------- GENERATE EXAM ----------------
  Future<void> generateExam() async {
    if (uploadedMaterialId == null || uploadedFileUrl == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).cardColor,
          content: Text(
            '⚠️ Upload material first',
            style: TextStyle(color: Theme.of(context).dividerColor),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
      return;
    }

    setState(() {
      generatingExam = true;
      examGenerated = false; // reset before generation
    });

    try {
      final payload = {
        'pdf_url': uploadedFileUrl,
        'metadata': {
          'material_id': uploadedMaterialId,
          'class_id': widget.classId, // ✅ NEW
          'subject': subjectCtrl.text.trim(),
          'teacher_id': supabase.auth.currentUser!.id,
        },
      };

      final res = await http.post(
        // Uri.parse('http://127.0.0.1:8000/question/generate-exam'),
        Uri.parse('${AppSecrets.backendURL}/question/generate-exam'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${supabase.auth.currentSession!.accessToken}',
        },
        body: jsonEncode(payload),
      );

      if (res.statusCode != 200) {
        throw Exception(_apiErrorMessage(res));
      }

      if (!mounted) return;
      setState(() {
        generatingExam = false;
        examGenerated = true; // ✅ only mark true on success
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).cardColor,
          content: Text(
            '✅ Exam generated successfully',
            style: TextStyle(color: Theme.of(context).dividerColor),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        generatingExam = false;
        examGenerated = false; // keep disabled state OFF on error
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).cardColor,
          content: Text(
            '❌ Exam Generation Error: $e',
            style: TextStyle(color: Theme.of(context).dividerColor),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  // ---------------- UI (UNCHANGED) ----------------
  @override
  Widget build(BuildContext context) {
    final blue = Theme.of(context).primaryColor;
    final liquidStyle =
        ThemeService.appStyleNotifier.value == AppStyle.liquidGlass;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'Upload & Generate',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
        ),
        iconTheme: IconThemeData(
          color: Colors.white, // <-- change back arrow color here
        ),
        centerTitle: true,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: AppStylePanel(
          radius: 16,
          normalColor: Theme.of(context).cardColor,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                liquidStyle
                    ? LiquidGlassField(
                        controller: subjectCtrl,
                        hint: 'Title',
                      )
                    : TextField(
                        controller: subjectCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Title',
                        ),
                      ),
                const SizedBox(height: 20),
                _styleActionButton(
                  icon: Icons.attach_file,
                  label: const Text('Pick PDF'),
                  onPressed: pickPDF,
                  color: Theme.of(context).primaryColor,
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    selectedFile?.name ?? 'No file selected',
                    style: const TextStyle(fontStyle: FontStyle.italic),
                  ),
                ),
                const SizedBox(height: 20),
                AppStyleActionButton(
                  onPressed: uploading || uploaded ? null : uploadMaterialOnly,
                  icon: uploading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          uploaded
                              ? Icons.check_circle
                              : Icons.upload_file_rounded,
                          color: Colors.white,
                        ),
                  label: Text(
                    uploading
                        ? 'Uploading...'
                        : uploaded
                        ? 'Uploaded'
                        : 'Upload Material',
                    style: const TextStyle(color: Colors.white),
                  ),
                  style: ButtonStyle(
                    backgroundColor: WidgetStateProperty.resolveWith((states) {
                      // Force green even when disabled
                      if (states.contains(WidgetState.disabled)) {
                        return uploaded ? Colors.green : Theme.of(context).primaryColor;
                      }
                      return uploaded ? Colors.green : Theme.of(context).primaryColor;
                    }),
                    foregroundColor: WidgetStateProperty.resolveWith((states) {
                      return Colors.white; // keep text/icon white when disabled
                    }),
                    padding: WidgetStateProperty.all(
                      const EdgeInsets.symmetric(vertical: 14),
                    ),
                    shape: WidgetStateProperty.all(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),
                AppStyleActionButton(
                  onPressed: generatingQuiz || quizGenerated
                      ? null
                      : generateQuiz,
                  icon: generatingQuiz
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          quizGenerated ? Icons.check_circle : Icons.quiz,
                          color: Colors.white,
                        ),
                  label: Text(
                    generatingQuiz
                        ? 'Generating Quiz...'
                        : quizGenerated
                        ? 'Quiz Generated'
                        : 'Generate Quiz',
                    style: const TextStyle(color: Colors.white),
                  ),
                  style: ButtonStyle(
                    backgroundColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.disabled)) {
                        return quizGenerated ? Colors.green : Theme.of(context).primaryColor;
                      }
                      return quizGenerated ? Colors.green : Theme.of(context).primaryColor;
                    }),
                    foregroundColor: WidgetStateProperty.all(Colors.white),
                    padding: WidgetStateProperty.all(
                      const EdgeInsets.symmetric(vertical: 14),
                    ),
                    shape: WidgetStateProperty.all(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),
                AppStyleActionButton(
                  onPressed: generatingExam || examGenerated
                      ? null
                      : generateExam,
                  icon: generatingExam
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          examGenerated
                              ? Icons.check_circle
                              : Icons.description,
                          color: Colors.white,
                        ),
                  label: Text(
                    generatingExam
                        ? 'Generating Exam...'
                        : examGenerated
                        ? 'Exam Generated'
                        : 'Generate Exam',
                    style: const TextStyle(color: Colors.white),
                  ),
                  style: ButtonStyle(
                    backgroundColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.disabled)) {
                        // when button is disabled
                        return examGenerated ? Colors.green : Theme.of(context).primaryColor;
                      }
                      // when button is enabled
                      return examGenerated ? Colors.green : Theme.of(context).primaryColor;
                    }),
                    foregroundColor: WidgetStateProperty.all(Colors.white),
                    padding: WidgetStateProperty.all(
                      const EdgeInsets.symmetric(vertical: 14),
                    ),
                    shape: WidgetStateProperty.all(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    overlayColor: WidgetStateProperty.all(Colors.transparent),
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

