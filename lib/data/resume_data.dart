/// Public résumé content, copied from the Figma design.
class Experience {
  const Experience({
    required this.title,
    required this.company,
    required this.team,
    required this.dates,
    required this.bullets,
  });
  final String title;
  final String company;
  final String team;
  final String dates;
  final List<String> bullets;
}

class Education {
  const Education({
    required this.school,
    required this.degreeLines,
    this.note,
    required this.gpa,
  });
  final String school;
  final List<String> degreeLines;
  final String? note;
  final String gpa;
}

class Leadership {
  const Leadership(this.title, this.dates, this.description);
  final String title;
  final String dates;
  final String description;
}

class Honor {
  const Honor(this.title, this.detail);
  final String title;
  final String detail;
}

class ResumeData {
  static const name = 'Revath Sankar';
  static const location = 'HARRISON, NJ  ·  AI / ML & BIOMEDICAL ENGINEERING';
  static const tagline =
      'Building AI at the intersection of engineering, healthcare & responsibility.';
  static const summary =
      'Associate Director, Forward Deployed Engineer at Novartis, previously Product Owner & ML Engineer at Pfizer. My work spans agentic systems, applied machine learning and responsible AI, grounded in biomedical engineering and computer science.';

  static const fields = [
    'Biomedical engineering',
    'Computer science',
    'Responsible AI',
  ];

  static const currently = 'Associate Director, Forward Deployed Engineer · Novartis Inc.';
  static const schoolsLine =
      'Columbia University  /  The University of Texas at Austin';

  static const experienceHeading = 'Applied AI. Responsible systems.';
  static const experienceNote =
      'The two Pfizer appointments below ran concurrently.';

  static const experience = [
    Experience(
      title: 'Associate Director, Forward Deployed Engineer',
      company: 'Novartis Inc. · East Hanover, NJ',
      team: '',
      dates: 'FEB 2026 — PRESENT',
      bullets: [
        'Deployed production-grade reusable agent reference implementations and autonomous workflows across enterprise initiatives.',
        'Directed a team of over 10 staff-level engineers managing the commercial AI engineering project portfolio.',
        'Architected an agentic adverse event triage and escalation platform on AWS and LangGraph, with over \$5M in projected savings.',
        'Led experimentation with hyperscaler vendors including LangSmith, AWS, Dataiku and Snowflake.',
        'Oversaw research in advanced GenAI, including A2A, harness engineering and memory management.',
      ],
    ),
    Experience(
      title: 'Product Owner & ML Engineer',
      company: 'Pfizer Inc. · New York, NY',
      team: 'Pfizer AI Product Center of Excellence Team',
      dates: 'JUL 2024 — FEB 2026',
      bullets: [
        'Directed a team of 20 engineers managing an oncology AI engineering project portfolio of over \$32.5MM.',
        'Engineered multi-agent models and advanced RAG patterns using LangChain and LangGraph; developed topic modelling with Hierarchical Dirichlet Processing and clustering.',
        'Supported research in RLHF, agentic development and Model Context Protocol (MCP).',
      ],
    ),
    Experience(
      title: 'Product Owner',
      company: 'Pfizer Inc. · New York, NY',
      team: 'Responsible AI Research Team',
      dates: 'JAN 2024 — FEB 2026',
      bullets: [
        'Designed organizational onboarding and escalation schemas for AI platforms valued at over \$250MM.',
        'Built a model evaluation API using PyTorch and DeepEval, assessing model data, mechanics and output.',
        'Developed model cards for bias, fairness and transparency, plus development audit trails; built ethical agentic evaluation infrastructure on AWS EC2 and Lambda.',
      ],
    ),
    Experience(
      title: 'Digital Rotational Associate',
      company: 'Pfizer Inc. · New York, NY',
      team: 'Digital rotational program',
      dates: 'JUN 2022 — JAN 2024',
      bullets: [
        'Developed DevSecOps chargeback automation and developer onboarding strategy; contributed an Ethical AI framework adopted by Pfizer.',
        'Created an onboarding escalation workflow for over \$30MM in external applications.',
        'Built Java Spring microservices for Virtual Twin scan approvals.',
      ],
    ),
  ];

  static const education = [
    Education(
      school: 'Columbia University',
      degreeLines: ['Master of Science', 'Biomedical Engineering'],
      note: 'Concentration in AI/ML',
      gpa: 'GPA 3.83 / 4.0',
    ),
    Education(
      school: 'The University of Texas at Austin',
      degreeLines: [
        'Bachelor of Science',
        'Biomedical Engineering and Computer Science',
      ],
      gpa: 'GPA 3.71 / 4.0',
    ),
  ];

  static const skills = [
    'Python',
    'TradML',
    'Large Language Models',
    'SQL',
    'R',
    'C++',
    'AWS',
    'LangChain',
    'LangGraph',
    'Transformers',
    'RLHF',
    'MCP',
  ];

  static const languages = 'Conversational Malayalam · Basic Spanish';
  static const interests =
      'Biotechnology, pharmaceuticals, AI, ultimate frisbee, robotics, rock climbing, tennis and reading.';

  static const leadershipHeading = 'Leading beyond the role.';
  static const leadership = [
    Leadership(
      'Pfizer Continuous Improvement Lead',
      'JUN 2022 — JAN 2024',
      'Rotational program website, data management and analytics.',
    ),
    Leadership(
      'Undergraduate Advisory Board',
      'APR 2020 — JUN 2022',
      'Vice President–Internal; class representative, BME EXPO and alumni speakers.',
    ),
    Leadership(
      'Goldwater Scholarship nominee',
      'DEC 2020 — FEB 2021',
      'Research proposal for non-invasive intracranial pressure monitoring with biological e-tattoos and ultrasound.',
    ),
  ];

  static const honors = [
    Honor('University Honors', 'Six semesters · Fall 2018–Fall 2022'),
    Honor('Harvard Business SVMP & VVM', 'Summer 2020'),
    Honor('Cleveland Clinic BME Alliance Research Intern',
        'COVID mask efficacy research · Summer 2020'),
    Honor('Dell Medical School HLA Program',
        'Clinical research data analysis · Summer 2020'),
    Honor('BMES Case Competition Finalist', 'Fall 2018'),
    Honor('Eagle Scout', 'Community blood drive · June 2013'),
  ];

  static const contactHeading = 'Let’s connect.';
  static const email = 'revathsankar@outlook.com';
  static const linkedIn = 'www.linkedin.com/in/revath-sankar';
  static const phone = '(469) 422-2022';
  static const place = 'Harrison, NJ';
}
