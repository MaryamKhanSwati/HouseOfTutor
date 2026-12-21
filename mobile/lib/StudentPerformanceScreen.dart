import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';

class StudentPerformanceScreen extends StatefulWidget {
  final bool tutorMode;
  const StudentPerformanceScreen({super.key, this.tutorMode=false});
  @override State<StudentPerformanceScreen> createState()=>_StudentPerformanceScreenState();
}
class _StudentPerformanceScreenState extends State<StudentPerformanceScreen>{
  List<dynamic> students=[]; int? selected; Map<String,dynamic>? report; bool loading=true; String? error;
  @override void initState(){super.initState();_load();}
  Future<void> _load() async { try {
    if(widget.tutorMode){final r=await ApiClient.get('/api/performance/students');if(r.statusCode!=200)throw Exception('Unable to load your students.');students=jsonDecode(r.body);if(selected==null&&students.isNotEmpty)selected=students.first['studentId'];if(selected!=null)await _report();}
    else {final r=await ApiClient.get('/api/performance/mine');if(r.statusCode!=200)throw Exception('Unable to load performance report.');report=jsonDecode(r.body);}
    if(mounted)setState(()=>loading=false);
  }catch(e){if(mounted)setState((){loading=false;error=e.toString().replaceFirst('Exception: ','');});} }
  Future<void> _report() async {final r=await ApiClient.get('/api/performance/students/$selected');if(r.statusCode!=200)throw Exception('Unable to load selected student report.');report=jsonDecode(r.body);}
  Widget _metric(String title,String value,double p)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(fontWeight:FontWeight.bold)),const SizedBox(height:8),LinearProgressIndicator(value:p.clamp(0,1)),const SizedBox(height:5),Text(value)])));
  @override Widget build(BuildContext context){return Scaffold(appBar:AppBar(title:Text(widget.tutorMode?'Student Performance':'My Performance')),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):ListView(padding:const EdgeInsets.all(16),children:[
    if(widget.tutorMode) DropdownButton<int>(value:selected,hint:const Text('Choose student'),isExpanded:true,items:students.map((s)=>DropdownMenuItem<int>(value:s['studentId'],child:Text(s['name']??'Student'))).toList(),onChanged:(v)async{setState(()=>selected=v);try{await _report();setState((){});}catch(e){setState(()=>error=e.toString());}}),
    if(report==null)const Text('No linked students found.') else ...[
      _metric('Attendance','${report!['attendancePercentage']}%',(report!['attendancePercentage'] as num).toDouble()/100),
      _metric('Average marks','${report!['averageMarks']}%',(report!['averageMarks'] as num).toDouble()/100),
      _metric('Learning progress','${report!['completedClasses']} / ${report!['totalClasses']} classes', (report!['totalClasses']==0?0:report!['completedClasses']/report!['totalClasses']).toDouble()),
      const ListTile(title:Text('Assessment marks'),subtitle:Text('Obtained / total')),
      ...(report!['marks'] as List).map((m)=>ListTile(title:Text('${m['title']} · ${m['assessmentType']}'),subtitle:Text('${m['marksObtained']} / ${m['totalMarks']} · ${m['assessmentDate']}'))),
      const ListTile(title:Text('Attendance history')),
      ...(report!['attendance'] as List).map((a)=>ListTile(leading:Icon(a['attendanceStatus']=='Present'?Icons.check_circle:Icons.cancel,color:a['attendanceStatus']=='Present'?Colors.green:Colors.red),title:Text(a['attendanceStatus']),subtitle:Text(a['markedAt'].toString()))),
      const ListTile(title:Text('Tutor progress notes')),
      ...(report!['notes'] as List).map((n)=>ListTile(leading:const Icon(Icons.notes),title:Text(n['note']),subtitle:Text(n['createdAt'].toString()))),
    ]]) );}
}
