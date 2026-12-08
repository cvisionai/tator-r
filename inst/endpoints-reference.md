# Tator R API Endpoints Reference

> Auto-generated from Tator OpenAPI schema (v0.0.0.dev0, 239 operations). Every operation can be called either as `api$<operation>(...)` or `api |> tator_<operation>(...)`. Use `api$help('<operation>', format = 'json')` for full live parameter and body schemas.

| Operation | Static Wrapper | Endpoint | Required Args | Summary |
| :--- | :--- | :--- | :--- | :--- |
| `clone_media_list` | `tator_clone_media_list()` | `POST /rest/CloneMedia/{project}` | `project`, `clone_media_spec` | Clone media list |
| `complete_upload` | `tator_complete_upload()` | `POST /rest/UploadCompletion/{project}` | `project`, `upload_completion_spec` | Complete upload |
| `create_affiliation` | `tator_create_affiliation()` | `POST /rest/Affiliations/{organization}` | `organization`, `affiliation_spec` | Create affiliation |
| `create_attribute_type` | `tator_create_attribute_type()` | `POST /rest/AttributeType/{id}` | `id`, `attribute_type_spec` | Create attribute type |
| `create_audio_file` | `tator_create_audio_file()` | `POST /rest/AudioFiles/{id}` | `id`, `audio_definition` | Create audio file |
| `create_auxiliary_file` | `tator_create_auxiliary_file()` | `POST /rest/AuxiliaryFiles/{id}` | `id`, `auxiliary_file_definition` | Create auxiliary file |
| `create_bookmark` | `tator_create_bookmark()` | `POST /rest/Bookmarks/{project}` | `project`, `bookmark_spec` | Create bookmark |
| `create_bucket` | `tator_create_bucket()` | `POST /rest/Buckets/{organization}` | `organization`, `bucket_spec` | Create bucket |
| `create_favorite` | `tator_create_favorite()` | `POST /rest/Favorites/{project}` | `project`, `favorite_spec` | Create favorite |
| `create_file` | `tator_create_file()` | `POST /rest/Files/{project}` | `project`, `file_spec` | Create file |
| `create_file_type` | `tator_create_file_type()` | `POST /rest/FileTypes/{project}` | `project`, `file_type_spec` | Create file type |
| `create_group` | `tator_create_group()` | `POST /rest/Groups/{organization}` | `organization`, `group_spec` | Create group |
| `create_hosted_template` | `tator_create_hosted_template()` | `POST /rest/HostedTemplates/{organization}` | `organization`, `hosted_template_spec` | Create hosted template |
| `create_image_file` | `tator_create_image_file()` | `POST /rest/ImageFiles/{id}` | `id`, `image_definition` | Create image file |
| `create_invitation` | `tator_create_invitation()` | `POST /rest/Invitations/{organization}` | `organization`, `invitation_spec` | Create invitation |
| `create_job_cluster` | `tator_create_job_cluster()` | `POST /rest/JobClusters/{organization}` | `organization`, `job_cluster_spec` | Create job cluster |
| `create_job_list` | `tator_create_job_list()` | `POST /rest/Jobs/{project}` | `project`, `job_spec` | Create job list |
| `create_leaf_list` | `tator_create_leaf_list()` | `POST /rest/Leaves/{project}` | `project`, `body` | Create leaf list |
| `create_leaf_type` | `tator_create_leaf_type()` | `POST /rest/LeafTypes/{project}` | `project`, `leaf_type_spec` | Create leaf type |
| `create_localization_list` | `tator_create_localization_list()` | `POST /rest/Localizations/{project}` | `project`, `body` | Create localization list |
| `create_localization_type` | `tator_create_localization_type()` | `POST /rest/LocalizationTypes/{project}` | `project`, `localization_type_spec` | Create localization type |
| `create_media_list` | `tator_create_media_list()` | `POST /rest/Medias/{project}` | `project`, `body` | Create media list |
| `create_media_type` | `tator_create_media_type()` | `POST /rest/MediaTypes/{project}` | `project`, `media_type_spec` | Create media type |
| `create_membership` | `tator_create_membership()` | `POST /rest/Memberships/{project}` | `project`, `membership_spec` | Create membership |
| `create_obtain_auth_token` | `tator_create_obtain_auth_token()` | `POST /rest/Token` | `credentials` | Create obtain auth token |
| `create_organization` | `tator_create_organization()` | `POST /rest/Organizations` | `organization_spec` | Create organization |
| `create_project` | `tator_create_project()` | `POST /rest/Projects` | `project_spec` | Create project |
| `create_raster_revision` | `tator_create_raster_revision()` | `POST /rest/RasterRevisions/{project}` | `project`, `raster_revision_spec` | Create raster revision |
| `create_row_protection` | `tator_create_row_protection()` | `POST /rest/RowProtections` | `row_protection_spec` | Create row protection |
| `create_section` | `tator_create_section()` | `POST /rest/Sections/{project}` | `project`, `section_spec` | Create section |
| `create_state_list` | `tator_create_state_list()` | `POST /rest/States/{project}` | `project`, `body` | Create state list |
| `create_state_type` | `tator_create_state_type()` | `POST /rest/StateTypes/{project}` | `project`, `state_type_spec` | Create state type |
| `create_temporary_file` | `tator_create_temporary_file()` | `POST /rest/TemporaryFiles/{project}` | `project`, `temporary_file_spec` | Create temporary file |
| `create_user` | `tator_create_user()` | `POST /rest/Users` | `user_spec` | Create user |
| `create_version` | `tator_create_version()` | `POST /rest/Versions/{project}` | `project`, `version_spec` | Create version |
| `create_video_file` | `tator_create_video_file()` | `POST /rest/VideoFiles/{id}` | `id`, `video_definition` | Create video file |
| `delete_affiliation` | `tator_delete_affiliation()` | `DELETE /rest/Affiliation/{id}` | `id` | Delete affiliation |
| `delete_algorithm` | `tator_delete_algorithm()` | `DELETE /rest/Algorithm/{id}` | `id` | Delete algorithm |
| `delete_announcement` | `tator_delete_announcement()` | `DELETE /rest/Announcement/{id}` | `id` | Delete announcement |
| `delete_applet` | `tator_delete_applet()` | `DELETE /rest/Applet/{id}` | `id` | Delete applet |
| `delete_attribute_type` | `tator_delete_attribute_type()` | `DELETE /rest/AttributeType/{id}` | `id`, `attribute_type_delete` | Delete attribute type |
| `delete_audio_file` | `tator_delete_audio_file()` | `DELETE /rest/AudioFile/{id}` | `id` | Delete audio file |
| `delete_auxiliary_file` | `tator_delete_auxiliary_file()` | `DELETE /rest/AuxiliaryFile/{id}` | `id` | Delete auxiliary file |
| `delete_bookmark` | `tator_delete_bookmark()` | `DELETE /rest/Bookmark/{id}` | `id` | Delete bookmark |
| `delete_bucket` | `tator_delete_bucket()` | `DELETE /rest/Bucket/{id}` | `id` | Delete bucket |
| `delete_favorite` | `tator_delete_favorite()` | `DELETE /rest/Favorite/{id}` | `id` | Delete favorite |
| `delete_file` | `tator_delete_file()` | `DELETE /rest/File/{id}` | `id` | Delete file |
| `delete_file_type` | `tator_delete_file_type()` | `DELETE /rest/FileType/{id}` | `id` | Delete file type |
| `delete_group` | `tator_delete_group()` | `DELETE /rest/Group/{id}` | `id` | Delete group |
| `delete_hosted_template` | `tator_delete_hosted_template()` | `DELETE /rest/HostedTemplate/{id}` | `id` | Delete hosted template |
| `delete_image_file` | `tator_delete_image_file()` | `DELETE /rest/ImageFile/{id}` | `id` | Delete image file |
| `delete_invitation` | `tator_delete_invitation()` | `DELETE /rest/Invitation/{id}` | `id` | Delete invitation |
| `delete_job` | `tator_delete_job()` | `DELETE /rest/Job/{uid}` | `uid` | Delete job |
| `delete_job_cluster` | `tator_delete_job_cluster()` | `DELETE /rest/JobCluster/{id}` | `id` | Delete job cluster |
| `delete_job_list` | `tator_delete_job_list()` | `DELETE /rest/Jobs/{project}` | `project` | Delete job list |
| `delete_leaf` | `tator_delete_leaf()` | `DELETE /rest/Leaf/{id}` | `id` | Delete leaf |
| `delete_leaf_list` | `tator_delete_leaf_list()` | `DELETE /rest/Leaves/{project}` | `project` | Delete leaf list |
| `delete_leaf_type` | `tator_delete_leaf_type()` | `DELETE /rest/LeafType/{id}` | `id` | Delete leaf type |
| `delete_localization` | `tator_delete_localization()` | `DELETE /rest/Localization/{id}` | `id` | Delete localization |
| `delete_localization_by_elemental_id` | `tator_delete_localization_by_elemental_id()` | `DELETE /rest/Localization/{version}/{elemental_id}` | `version`, `elemental_id` | Delete localization by elemental id |
| `delete_localization_list` | `tator_delete_localization_list()` | `DELETE /rest/Localizations/{project}` | `project` | Delete localization list |
| `delete_localization_type` | `tator_delete_localization_type()` | `DELETE /rest/LocalizationType/{id}` | `id` | Delete localization type |
| `delete_media` | `tator_delete_media()` | `DELETE /rest/Media/{id}` | `id` | Delete media |
| `delete_media_list` | `tator_delete_media_list()` | `DELETE /rest/Medias/{project}` | `project` | Delete media list |
| `delete_media_type` | `tator_delete_media_type()` | `DELETE /rest/MediaType/{id}` | `id` | Delete media type |
| `delete_membership` | `tator_delete_membership()` | `DELETE /rest/Membership/{id}` | `id` | Delete membership |
| `delete_organization` | `tator_delete_organization()` | `DELETE /rest/Organization/{id}` | `id` | Delete organization |
| `delete_project` | `tator_delete_project()` | `DELETE /rest/Project/{id}` | `id` | Delete project |
| `delete_row_protection` | `tator_delete_row_protection()` | `DELETE /rest/RowProtection/{id}` | `id` | Delete row protection |
| `delete_section` | `tator_delete_section()` | `DELETE /rest/Section/{id}` | `id` | Delete section |
| `delete_state` | `tator_delete_state()` | `DELETE /rest/State/{id}` | `id` | Delete state |
| `delete_state_by_elemental_id` | `tator_delete_state_by_elemental_id()` | `DELETE /rest/State/{version}/{elemental_id}` | `version`, `elemental_id` | Delete state by elemental id |
| `delete_state_list` | `tator_delete_state_list()` | `DELETE /rest/States/{project}` | `project` | Delete state list |
| `delete_state_type` | `tator_delete_state_type()` | `DELETE /rest/StateType/{id}` | `id` | Delete state type |
| `delete_temporary_file` | `tator_delete_temporary_file()` | `DELETE /rest/TemporaryFile/{id}` | `id` | Delete temporary file |
| `delete_temporary_file_list` | `tator_delete_temporary_file_list()` | `DELETE /rest/TemporaryFiles/{project}` | `project` | Delete temporary file list |
| `delete_transcode` | `tator_delete_transcode()` | `DELETE /rest/Transcode/{uid}` | `uid` | Delete transcode |
| `delete_transcode_list` | `tator_delete_transcode_list()` | `DELETE /rest/Transcodes/{project}` | `project` | Delete transcode list |
| `delete_version` | `tator_delete_version()` | `DELETE /rest/Version/{id}` | `id` | Delete version |
| `delete_video_file` | `tator_delete_video_file()` | `DELETE /rest/VideoFile/{id}` | `id` | Delete video file |
| `get_affiliation` | `tator_get_affiliation()` | `GET /rest/Affiliation/{id}` | `id` | Get affiliation |
| `get_affiliation_list` | `tator_get_affiliation_list()` | `GET /rest/Affiliations/{organization}` | `organization` | Get affiliation list |
| `get_algorithm` | `tator_get_algorithm()` | `GET /rest/Algorithm/{id}` | `id` | Get algorithm |
| `get_algorithm_list` | `tator_get_algorithm_list()` | `GET /rest/Algorithms/{project}` | `project` | Get algorithm list |
| `get_announcement_list` | `tator_get_announcement_list()` | `GET /rest/Announcements` | — | Get announcement list |
| `get_applet` | `tator_get_applet()` | `GET /rest/Applet/{id}` | `id` | Get applet |
| `get_applet_list` | `tator_get_applet_list()` | `GET /rest/Applets/{project}` | `project` | Get applet list |
| `get_audio_file` | `tator_get_audio_file()` | `GET /rest/AudioFile/{id}` | `id` | Get audio file |
| `get_audio_file_list` | `tator_get_audio_file_list()` | `GET /rest/AudioFiles/{id}` | `id` | Get audio file list |
| `get_auxiliary_file` | `tator_get_auxiliary_file()` | `GET /rest/AuxiliaryFile/{id}` | `id` | Get auxiliary file |
| `get_auxiliary_file_list` | `tator_get_auxiliary_file_list()` | `GET /rest/AuxiliaryFiles/{id}` | `id` | Get auxiliary file list |
| `get_bookmark` | `tator_get_bookmark()` | `GET /rest/Bookmark/{id}` | `id` | Get bookmark |
| `get_bookmark_list` | `tator_get_bookmark_list()` | `GET /rest/Bookmarks/{project}` | `project` | Get bookmark list |
| `get_bucket` | `tator_get_bucket()` | `GET /rest/Bucket/{id}` | `id` | Get bucket |
| `get_bucket_list` | `tator_get_bucket_list()` | `GET /rest/Buckets/{organization}` | `organization` | Get bucket list |
| `get_change_log_list` | `tator_get_change_log_list()` | `GET /rest/ChangeLog/{project}` | `project` | Get change log list |
| `get_clip` | `tator_get_clip()` | `GET /rest/GetClip/{id}` | `id` | Get clip |
| `get_cloned_media` | `tator_get_cloned_media()` | `GET /rest/GetClonedMedia/{id}` | `id` | Get cloned media |
| `get_download_info` | `tator_get_download_info()` | `POST /rest/DownloadInfo/{project}` | `project`, `download_info_spec` | Get download info |
| `get_favorite` | `tator_get_favorite()` | `GET /rest/Favorite/{id}` | `id` | Get favorite |
| `get_favorite_list` | `tator_get_favorite_list()` | `GET /rest/Favorites/{project}` | `project` | Get favorite list |
| `get_file` | `tator_get_file()` | `GET /rest/File/{id}` | `id` | Get file |
| `get_file_list` | `tator_get_file_list()` | `GET /rest/Files/{project}` | `project` | Get file list |
| `get_file_type` | `tator_get_file_type()` | `GET /rest/FileType/{id}` | `id` | Get file type |
| `get_file_type_list` | `tator_get_file_type_list()` | `GET /rest/FileTypes/{project}` | `project` | Get file type list |
| `get_frame` | `tator_get_frame()` | `GET /rest/GetFrame/{id}` | `id` | Get frame |
| `get_group` | `tator_get_group()` | `GET /rest/Group/{id}` | `id` | Get group |
| `get_group_list` | `tator_get_group_list()` | `GET /rest/Groups/{organization}` | `organization` | Get group list |
| `get_hosted_template` | `tator_get_hosted_template()` | `GET /rest/HostedTemplate/{id}` | `id` | Get hosted template |
| `get_hosted_template_list` | `tator_get_hosted_template_list()` | `GET /rest/HostedTemplates/{organization}` | `organization` | Get hosted template list |
| `get_image_file` | `tator_get_image_file()` | `GET /rest/ImageFile/{id}` | `id` | Get image file |
| `get_image_file_list` | `tator_get_image_file_list()` | `GET /rest/ImageFiles/{id}` | `id` | Get image file list |
| `get_invitation` | `tator_get_invitation()` | `GET /rest/Invitation/{id}` | `id` | Get invitation |
| `get_invitation_list` | `tator_get_invitation_list()` | `GET /rest/Invitations/{organization}` | `organization` | Get invitation list |
| `get_job` | `tator_get_job()` | `GET /rest/Job/{uid}` | `uid` | Get job |
| `get_job_cluster` | `tator_get_job_cluster()` | `GET /rest/JobCluster/{id}` | `id` | Get job cluster |
| `get_job_cluster_list` | `tator_get_job_cluster_list()` | `GET /rest/JobClusters/{organization}` | `organization` | Get job cluster list |
| `get_job_list` | `tator_get_job_list()` | `GET /rest/Jobs/{project}` | `project` | Get job list |
| `get_leaf` | `tator_get_leaf()` | `GET /rest/Leaf/{id}` | `id` | Get leaf |
| `get_leaf_count` | `tator_get_leaf_count()` | `GET /rest/LeafCount/{project}` | `project` | Get leaf count |
| `get_leaf_count_by_id` | `tator_get_leaf_count_by_id()` | `PUT /rest/LeafCount/{project}` | `project`, `leaf_id_query` | Get leaf count by id |
| `get_leaf_list` | `tator_get_leaf_list()` | `GET /rest/Leaves/{project}` | `project` | Get leaf list |
| `get_leaf_list_by_id` | `tator_get_leaf_list_by_id()` | `PUT /rest/Leaves/{project}` | `project`, `leaf_id_query` | Get leaf list by id |
| `get_leaf_type` | `tator_get_leaf_type()` | `GET /rest/LeafType/{id}` | `id` | Get leaf type |
| `get_leaf_type_list` | `tator_get_leaf_type_list()` | `GET /rest/LeafTypes/{project}` | `project` | Get leaf type list |
| `get_localization` | `tator_get_localization()` | `GET /rest/Localization/{id}` | `id` | Get localization |
| `get_localization_by_elemental_id` | `tator_get_localization_by_elemental_id()` | `GET /rest/Localization/{version}/{elemental_id}` | `version`, `elemental_id` | Get localization by elemental id |
| `get_localization_count` | `tator_get_localization_count()` | `GET /rest/LocalizationCount/{project}` | `project` | Get localization count |
| `get_localization_count_by_id` | `tator_get_localization_count_by_id()` | `PUT /rest/LocalizationCount/{project}` | `project`, `localization_id_query` | Get localization count by id |
| `get_localization_graphic` | `tator_get_localization_graphic()` | `GET /rest/LocalizationGraphic/{id}` | `id` | Get localization graphic |
| `get_localization_graphics_batch` | `tator_get_localization_graphics_batch()` | `GET /rest/LocalizationGraphics/{id}` | `id` | Get localization graphics batch |
| `get_localization_list` | `tator_get_localization_list()` | `GET /rest/Localizations/{project}` | `project` | Get localization list |
| `get_localization_list_by_id` | `tator_get_localization_list_by_id()` | `PUT /rest/Localizations/{project}` | `project`, `localization_id_query` | Get localization list by id |
| `get_localization_raster` | `tator_get_localization_raster()` | `GET /rest/LocalizationRaster/{id}` | `id` | Get localization raster |
| `get_localization_raster_batch` | `tator_get_localization_raster_batch()` | `POST /rest/LocalizationRasters/{project}` | `project`, `raster_batch_spec` | Get localization raster batch |
| `get_localization_type` | `tator_get_localization_type()` | `GET /rest/LocalizationType/{id}` | `id` | Get localization type |
| `get_localization_type_list` | `tator_get_localization_type_list()` | `GET /rest/LocalizationTypes/{project}` | `project` | Get localization type list |
| `get_media` | `tator_get_media()` | `GET /rest/Media/{id}` | `id` | Get media |
| `get_media_by_name` | `tator_get_media_by_name()` | `GET /rest/MediaByName` | — | Get media by name |
| `get_media_count` | `tator_get_media_count()` | `GET /rest/MediaCount/{project}` | `project` | Get media count |
| `get_media_count_by_id` | `tator_get_media_count_by_id()` | `PUT /rest/MediaCount/{project}` | `project`, `media_id_query` | Get media count by id |
| `get_media_list` | `tator_get_media_list()` | `GET /rest/Medias/{project}` | `project` | Get media list |
| `get_media_list_by_id` | `tator_get_media_list_by_id()` | `PUT /rest/Medias/{project}` | `project`, `media_id_query` | Get media list by id |
| `get_media_next` | `tator_get_media_next()` | `GET /rest/MediaNext/{id}` | `id` | Get media next |
| `get_media_prev` | `tator_get_media_prev()` | `GET /rest/MediaPrev/{id}` | `id` | Get media prev |
| `get_media_stats` | `tator_get_media_stats()` | `GET /rest/MediaStats/{project}` | `project` | Get media stats |
| `get_media_type` | `tator_get_media_type()` | `GET /rest/MediaType/{id}` | `id` | Get media type |
| `get_media_type_list` | `tator_get_media_type_list()` | `GET /rest/MediaTypes/{project}` | `project` | Get media type list |
| `get_membership` | `tator_get_membership()` | `GET /rest/Membership/{id}` | `id` | Get membership |
| `get_membership_list` | `tator_get_membership_list()` | `GET /rest/Memberships/{project}` | `project` | Get membership list |
| `get_organization` | `tator_get_organization()` | `GET /rest/Organization/{id}` | `id` | Get organization |
| `get_organization_list` | `tator_get_organization_list()` | `GET /rest/Organizations` | — | Get organization list |
| `get_organization_upload_info` | `tator_get_organization_upload_info()` | `GET /rest/OrganizationUploadInfo/{organization}` | `organization` | Get organization upload info |
| `get_permalink` | `tator_get_permalink()` | `GET /rest/Permalink/{id}` | `id` | Get permalink |
| `get_project` | `tator_get_project()` | `GET /rest/Project/{id}` | `id` | Get project |
| `get_project_list` | `tator_get_project_list()` | `GET /rest/Projects` | — | Get project list |
| `get_raster_revision` | `tator_get_raster_revision()` | `GET /rest/RasterRevision/{id}` | `id` | Get raster revision |
| `get_row_protection` | `tator_get_row_protection()` | `GET /rest/RowProtection/{id}` | `id` | Get row protection |
| `get_row_protection_list` | `tator_get_row_protection_list()` | `GET /rest/RowProtections` | — | Get row protection list |
| `get_section` | `tator_get_section()` | `GET /rest/Section/{id}` | `id` | Get section |
| `get_section_list` | `tator_get_section_list()` | `GET /rest/Sections/{project}` | `project` | Get section list |
| `get_state` | `tator_get_state()` | `GET /rest/State/{id}` | `id` | Get state |
| `get_state_by_elemental_id` | `tator_get_state_by_elemental_id()` | `GET /rest/State/{version}/{elemental_id}` | `version`, `elemental_id` | Get state by elemental id |
| `get_state_count` | `tator_get_state_count()` | `GET /rest/StateCount/{project}` | `project` | Get state count |
| `get_state_count_by_id` | `tator_get_state_count_by_id()` | `PUT /rest/StateCount/{project}` | `project`, `state_id_query` | Get state count by id |
| `get_state_graphic` | `tator_get_state_graphic()` | `GET /rest/StateGraphic/{id}` | `id` | Get state graphic |
| `get_state_list` | `tator_get_state_list()` | `GET /rest/States/{project}` | `project` | Get state list |
| `get_state_list_by_id` | `tator_get_state_list_by_id()` | `PUT /rest/States/{project}` | `project`, `state_id_query` | Get state list by id |
| `get_state_type` | `tator_get_state_type()` | `GET /rest/StateType/{id}` | `id` | Get state type |
| `get_state_type_list` | `tator_get_state_type_list()` | `GET /rest/StateTypes/{project}` | `project` | Get state type list |
| `get_temporary_file` | `tator_get_temporary_file()` | `GET /rest/TemporaryFile/{id}` | `id` | Get temporary file |
| `get_temporary_file_list` | `tator_get_temporary_file_list()` | `GET /rest/TemporaryFiles/{project}` | `project` | Get temporary file list |
| `get_transcode` | `tator_get_transcode()` | `GET /rest/Transcode/{uid}` | `uid` | Get transcode |
| `get_transcode_list` | `tator_get_transcode_list()` | `GET /rest/Transcodes/{project}` | `project` | Get transcode list |
| `get_transcode_list_by_id` | `tator_get_transcode_list_by_id()` | `PUT /rest/Transcodes/{project}` | `project`, `media_id_query` | Get transcode list by id |
| `get_upload_info` | `tator_get_upload_info()` | `GET /rest/UploadInfo/{project}` | `project` | Get upload info |
| `get_user` | `tator_get_user()` | `GET /rest/User/{id}` | `id` | Get user |
| `get_user_list` | `tator_get_user_list()` | `GET /rest/Users` | — | Get user list |
| `get_version` | `tator_get_version()` | `GET /rest/Version/{id}` | `id` | Get version |
| `get_version_list` | `tator_get_version_list()` | `GET /rest/Versions/{project}` | `project` | Get version list |
| `get_video_file` | `tator_get_video_file()` | `GET /rest/VideoFile/{id}` | `id` | Get video file |
| `get_video_file_list` | `tator_get_video_file_list()` | `GET /rest/VideoFiles/{id}` | `id` | Get video file list |
| `health_check` | `tator_health_check()` | `GET /rest/HealthCheck` | — | Health check |
| `health_check_full` | `tator_health_check_full()` | `GET /rest/HealthCheckFull` | — | Health check full |
| `leaf_suggestion` | `tator_leaf_suggestion()` | `GET /rest/Leaves/Suggestion/{ancestor}/{project}` | `ancestor`, `project` | Leaf suggestion |
| `merge_states` | `tator_merge_states()` | `PATCH /rest/MergeStates/{id}` | `id`, `state_merge_update` | Merge states |
| `notify` | `tator_notify()` | `POST /rest/Notify` | `notify_spec` | Notify |
| `register_algorithm` | `tator_register_algorithm()` | `POST /rest/Algorithms/{project}` | `project`, `algorithm_spec` | Register algorithm |
| `register_applet` | `tator_register_applet()` | `POST /rest/Applets/{project}` | `project`, `applet_spec` | Register applet |
| `replace_attribute_type` | `tator_replace_attribute_type()` | `PUT /rest/AttributeType/{id}` | `id`, `attribute_type_update` | Replace attribute type |
| `row_protection_list_a_p_i` | `tator_row_protection_list_a_p_i()` | `DELETE /rest/RowProtections` | — | Row protection list a p i |
| `save_algorithm_manifest` | `tator_save_algorithm_manifest()` | `POST /rest/SaveAlgorithmManifest/{project}` | `project`, `algorithm_manifest_spec` | Save algorithm manifest |
| `save_generic_file` | `tator_save_generic_file()` | `POST /rest/SaveGenericFile/{project}` | `project`, `generic_file_spec` | Save generic file |
| `section_list_a_p_i` | `tator_section_list_a_p_i()` | `DELETE /rest/Sections/{project}` | `project` | Section list a p i |
| `send_email` | `tator_send_email()` | `POST /rest/Email/{project}` | `project`, `email_spec` | Send email |
| `transcode` | `tator_transcode()` | `POST /rest/Transcodes/{project}` | `project`, `transcode_spec` | Transcode |
| `trim_state_end` | `tator_trim_state_end()` | `PATCH /rest/TrimStateEnd/{id}` | `id`, `state_trim_update` | Trim state end |
| `update_affiliation` | `tator_update_affiliation()` | `PATCH /rest/Affiliation/{id}` | `id`, `affiliation_update` | Update affiliation |
| `update_algorithm` | `tator_update_algorithm()` | `PATCH /rest/Algorithm/{id}` | `id`, `algorithm_update_spec` | Update algorithm |
| `update_applet` | `tator_update_applet()` | `PATCH /rest/Applet/{id}` | `id`, `applet_spec` | Update applet |
| `update_attribute_type` | `tator_update_attribute_type()` | `PATCH /rest/AttributeType/{id}` | `id`, `attribute_type_update` | Update attribute type |
| `update_audio_file` | `tator_update_audio_file()` | `PATCH /rest/AudioFile/{id}` | `id`, `audio_definition` | Update audio file |
| `update_auxiliary_file` | `tator_update_auxiliary_file()` | `PATCH /rest/AuxiliaryFile/{id}` | `id`, `auxiliary_file_definition` | Update auxiliary file |
| `update_bookmark` | `tator_update_bookmark()` | `PATCH /rest/Bookmark/{id}` | `id`, `bookmark_update` | Update bookmark |
| `update_bucket` | `tator_update_bucket()` | `PATCH /rest/Bucket/{id}` | `id`, `bucket_update` | Update bucket |
| `update_favorite` | `tator_update_favorite()` | `PATCH /rest/Favorite/{id}` | `id`, `favorite_update` | Update favorite |
| `update_file` | `tator_update_file()` | `PATCH /rest/File/{id}` | `id`, `file_update` | Update file |
| `update_file_type` | `tator_update_file_type()` | `PATCH /rest/FileType/{id}` | `id`, `file_type_update` | Update file type |
| `update_group` | `tator_update_group()` | `PATCH /rest/Group/{id}` | `id`, `group_update_spec` | Update group |
| `update_hosted_template` | `tator_update_hosted_template()` | `PATCH /rest/HostedTemplate/{id}` | `id`, `hosted_template_spec` | Update hosted template |
| `update_image_file` | `tator_update_image_file()` | `PATCH /rest/ImageFile/{id}` | `id`, `image_definition` | Update image file |
| `update_invitation` | `tator_update_invitation()` | `PATCH /rest/Invitation/{id}` | `id`, `invitation_update` | Update invitation |
| `update_job_cluster` | `tator_update_job_cluster()` | `PATCH /rest/JobCluster/{id}` | `id`, `job_cluster_spec` | Update job cluster |
| `update_leaf` | `tator_update_leaf()` | `PATCH /rest/Leaf/{id}` | `id`, `leaf_update` | Update leaf |
| `update_leaf_list` | `tator_update_leaf_list()` | `PATCH /rest/Leaves/{project}` | `project`, `leaf_bulk_update` | Update leaf list |
| `update_leaf_type` | `tator_update_leaf_type()` | `PATCH /rest/LeafType/{id}` | `id`, `leaf_type_update` | Update leaf type |
| `update_localization` | `tator_update_localization()` | `PATCH /rest/Localization/{id}` | `id`, `localization_update` | Update localization |
| `update_localization_by_elemental_id` | `tator_update_localization_by_elemental_id()` | `PATCH /rest/Localization/{version}/{elemental_id}` | `version`, `elemental_id`, `localization_update` | Update localization by elemental id |
| `update_localization_list` | `tator_update_localization_list()` | `PATCH /rest/Localizations/{project}` | `project`, `localization_bulk_update` | Update localization list |
| `update_localization_type` | `tator_update_localization_type()` | `PATCH /rest/LocalizationType/{id}` | `id`, `localization_type_update` | Update localization type |
| `update_media` | `tator_update_media()` | `PATCH /rest/Media/{id}` | `id`, `media_update` | Update media |
| `update_media_list` | `tator_update_media_list()` | `PATCH /rest/Medias/{project}` | `project`, `media_bulk_update` | Update media list |
| `update_media_type` | `tator_update_media_type()` | `PATCH /rest/MediaType/{id}` | `id`, `media_type_update` | Update media type |
| `update_membership` | `tator_update_membership()` | `PATCH /rest/Membership/{id}` | `id`, `membership_update` | Update membership |
| `update_organization` | `tator_update_organization()` | `PATCH /rest/Organization/{id}` | `id`, `organization_update` | Update organization |
| `update_project` | `tator_update_project()` | `PATCH /rest/Project/{id}` | `id`, `project_update` | Update project |
| `update_row_protection` | `tator_update_row_protection()` | `PATCH /rest/RowProtection/{id}` | `id`, `row_protection_update_spec` | Update row protection |
| `update_section` | `tator_update_section()` | `PATCH /rest/Section/{id}` | `id`, `section_update` | Update section |
| `update_section_list` | `tator_update_section_list()` | `PATCH /rest/Sections/{project}` | `project`, `section_bulk_update` | Update section list |
| `update_state` | `tator_update_state()` | `PATCH /rest/State/{id}` | `id`, `state_update` | Update state |
| `update_state_by_elemental_id` | `tator_update_state_by_elemental_id()` | `PATCH /rest/State/{version}/{elemental_id}` | `version`, `elemental_id`, `state_update` | Update state by elemental id |
| `update_state_list` | `tator_update_state_list()` | `PATCH /rest/States/{project}` | `project`, `state_bulk_update` | Update state list |
| `update_state_type` | `tator_update_state_type()` | `PATCH /rest/StateType/{id}` | `id`, `state_type_update` | Update state type |
| `update_user` | `tator_update_user()` | `PATCH /rest/User/{id}` | `id`, `user_update` | Update user |
| `update_version` | `tator_update_version()` | `PATCH /rest/Version/{id}` | `id`, `version_update` | Update version |
| `update_video_file` | `tator_update_video_file()` | `PATCH /rest/VideoFile/{id}` | `id`, `video_definition` | Update video file |
| `upload_raster_revision` | `tator_upload_raster_revision()` | `PUT /rest/RasterRevision/{id}` | `id`, `body` | Upload raster revision |
| `user_exists` | `tator_user_exists()` | `GET /rest/User/Exists` | — | User exists |
| `whoami` | `tator_whoami()` | `GET /rest/User/GetCurrent` | — | Whoami |
